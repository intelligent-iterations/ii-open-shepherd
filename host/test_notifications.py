from pathlib import Path
from contextlib import closing
from datetime import datetime, timezone
import json
import os
import sqlite3
import time
import tempfile
import unittest
from unittest.mock import patch
import relay_herdr as relay


class HostDiscovery(unittest.TestCase):
    def test_only_online_tailnet_peers_in_this_accounts_ssh_records(self):
        import base64
        import hmac
        name = "server.example.ts.net"
        salt = b"SSH salt"
        digest = base64.b64encode(hmac.digest(salt, name.encode(), "sha1")).decode()
        lines = ["|1|"+base64.b64encode(salt).decode()+"|"+digest+" ssh-ed25519 key",
                 "offline,expired,external ssh-ed25519 key", "@revoked unknown ssh-ed25519 key"]
        def peer(host, ip, **extra):
            return {"DNSName":host+".", "TailscaleIPs":[ip], "Online":True, **extra}
        status = {"Peer":{"a":peer(name, "100.70.0.1"), "b":peer("offline","100.70.0.2",Online=False),
                          "c":peer("unknown","100.70.0.3"), "d":peer("expired","100.70.0.4",Expired=True),
                          "e":peer("external","192.168.1.1")}}
        self.assertEqual(relay.known_tailnet_hosts(status, lines),[{"name":"server","host":"100.70.0.1","port":22}])


class MobileNavigation(unittest.TestCase):
    def test_startup_is_opt_in_and_cannot_replace_a_notification_target(self):
        for enabled, resume, generation, launch in (
            (False, None, None, False), (True, None, None, True),
            (True, "gone", None, True), (True, "gone", "1:2:3", False)):
            with self.subTest(enabled=enabled, resume=resume, generation=generation), \
                 patch.object(relay, "session_socket", return_value=Path("/missing.sock")), \
                 patch.object(relay.os, "ttyname", return_value="/dev/ttys001"), \
                 patch.object(relay.shutil, "which", return_value="/bin/herdr"), \
                 patch.object(relay.subprocess, "run", side_effect=OSError) as attach, \
                 patch.object(relay.os, "execv", side_effect=SystemExit) as shell, \
                 patch("builtins.print"), patch.dict(relay.os.environ, {"SHELL":"/bin/sh"}):
                with self.assertRaises(SystemExit):
                    relay.open_shell(relay.database(":memory:"), "test-terminal",
                                     resume, generation, start=enabled)
                if launch:
                    attach.assert_called_once_with(["/bin/herdr"])
                else:
                    attach.assert_not_called()
                shell.assert_called_once_with("/bin/sh", ["-sh"])

    def test_recovery_does_not_recreate_a_removed_session(self):
        with tempfile.TemporaryDirectory() as temp:
            db = relay.database(Path(temp)/"test.sqlite")
            with patch.object(relay, "session_socket", return_value=Path(temp)/"missing.sock"), \
                 patch.object(relay.os, "ttyname", return_value="/dev/ttys001"), \
                 patch.object(relay.subprocess, "run") as attach, \
                 patch.object(relay.os, "execv", side_effect=SystemExit) as shell, \
                 patch.dict(relay.os.environ, {"SHELL":"/bin/sh"}):
                with self.assertRaises(SystemExit):
                    relay.open_shell(db, "test-terminal", "deleted")
                attach.assert_not_called()
                shell.assert_called_once_with("/bin/sh", ["-sh"])
            with closing(sqlite3.connect(Path(temp)/"test.sqlite")) as check:
                self.assertEqual(check.execute("SELECT tty FROM terminals WHERE id=?", ("test-terminal",)).fetchone()[0], "ttys001")

    def test_mobile_tabs_identify_the_active_pane_without_terminal_output(self):
        state = {"focused_tab_id":"w2:tA", "workspaces":[{"workspace_id":"w2","label":"Deploy"}],
                 "layouts":[{"tab_id":"w2:tA","focused_pane_id":"w2:p2"}],
                 "tabs":[{"tab_id":"w2:tA","workspace_id":"w2","number":1,"label":"1","agent_status":"working"}],
                 "panes":[{"pane_id":"w2:p1","cwd":"/other"}, {"pane_id":"w2:p2","cwd":"/workspace/fixture",
                    "foreground_cwd":"/project/mobile","agent":"codex","terminal_title":"private title"}]}
        result=relay.mobile_tabs(state)
        tab=result["tabs"][0]
        self.assertEqual((result["active"],tab["label"],tab["workspace"],tab["agent"],tab["state"]),
                         ("w2:tA","mobile","Deploy","codex","working"))
        self.assertNotIn("private title", str(result))
        self.assertNotIn("/project",str(result))

    def test_tab_status_and_per_agent_details_come_from_the_same_snapshot(self):
        state = {"focused_tab_id":"w1:t2", "workspaces":[{"workspace_id":"w1", "number":1}],
                 "layouts":[{"tab_id":"w1:t2", "focused_pane_id":"w1:p3"}],
                 "tabs":[{"tab_id":"w1:t2", "workspace_id":"w1","agent_status":"blocked","number":2}],
                 "panes":[{"tab_id":"w1:t2", "pane_id":"w1:p3","focused":True,"agent":"editor",
                           "agent_status":"working","tokens":{"private":"hidden"}},
                          {"tab_id":"w1:t2", "pane_id":"w1:p4","display_agent":"Builder","agent_status":"blocked"},
                          {"tab_id":"w1:t2", "pane_id":"w1:p5","agent_status":"unknown"}]}
        tab = relay.mobile_tabs(state)["tabs"][0]
        self.assertEqual(tab["agent"],"Builder")
        self.assertEqual([(a["name"],a["state"]) for a in tab["agents"]],
                         [("Builder","blocked"),("editor","working")])
        self.assertEqual([a["paneId"] for a in tab["agents"]], ["w1:p4", "w1:p3"])
        self.assertNotIn("hidden", str(tab))

    def test_agents_carry_herdr_order_counters_but_never_terminal_titles(self):
        state = {"focused_tab_id":"w1:t1", "workspaces":[{"workspace_id":"w1", "number":1}],
                 "layouts":[{"tab_id":"w1:t1", "focused_pane_id":"w1:p1"}],
                 "tabs":[{"tab_id":"w1:t1", "workspace_id":"w1", "number":1}],
                 "panes":[{"tab_id":"w1:t1", "pane_id":"w1:p1", "agent":"claude", "agent_status":"done",
                           "terminal_title_stripped":"private topic"},
                          {"tab_id":"w1:t1", "pane_id":"w1:p2", "agent":"codex", "agent_status":"idle"},
                          {"tab_id":"w1:t1", "pane_id":"w1:p3", "agent":"codex", "agent_status":"working"}],
                 "agents":[{"pane_id":"w1:p1", "state_change_seq":41, "completion_seq":41,
                            "terminal_title":"private topic"},
                           {"pane_id":"w1:p2", "state_change_seq":9}]}
        agents = {a["paneId"]: a for a in relay.mobile_tabs(state)["tabs"][0]["agents"]}
        self.assertEqual({p: (a["changed"], a["finished"]) for p, a in agents.items()},
                         {"w1:p1": (41, 41), "w1:p2": (9, None), "w1:p3": (None, None)})
        self.assertNotIn("private topic", str(agents))
        del state["agents"]
        self.assertEqual(relay.mobile_tabs(state)["tabs"][0]["agents"][0]["finished"], None)

    def test_notification_follows_the_pane_to_its_current_tab(self):
        focused = {"pane":{"pane_id":"w2:p9","tab_id":"w2:t7","focused":True}}
        with patch.object(relay,"detect",return_value="work"), \
             patch.object(relay,"socket_generation",return_value="1:2:3"), \
             patch.object(relay,"herdr_rpc",return_value=focused) as rpc:
            for session,generation,pane in [("other","1:2:3","w2:p9"),
                                             ("work","1:2:4","w2:p9"),
                                             ("work","1:2:3","w2:p9 extra")]:
                with self.assertRaises(ValueError):
                    relay.focus_completion(None,"tty",session,generation,pane)
            rpc.assert_not_called()
            self.assertEqual(relay.focus_completion(None,"tty","work","1:2:3","w2:p9"), "w2:t7")
            rpc.assert_called_once_with(relay.session_socket("work"), "pane.focus", {"pane_id":"w2:p9"})

    def test_stale_terminal_cannot_focus_another_session(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.execute("CREATE TABLE terminals(id,tty,pid)")
            db.execute("INSERT INTO terminals VALUES('test','ttys001',42)")
            with patch.object(relay,"terminal_session",return_value="another"), patch.object(relay,"herdr_rpc") as rpc:
                with self.assertRaises(ValueError):
                    relay.navigate(db,"test","default","w2:tA")
                rpc.assert_not_called()


class Notifications(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.agents = [{"pane_id":"w1:p1","completion_seq":7}]
        self.socket = Path(self.directory.name)/"fixture"
        self.socket.touch()

    def observe(self, previews=True, previous=None, waiting=None):
        with patch.object(relay, "session_socket", return_value=self.socket), \
             patch.object(relay, "snapshot", return_value=self.agents):
            return relay.observation("default", previews, previous or {}, waiting)

    def advance(self, previous):
        self.agents[0]["completion_seq"] += 1
        return self.observe(previous=previous)

    def test_basic_mode_never_consults_transcripts(self):
        with patch.object(relay, "final_reply", side_effect=AssertionError):
            self.assertEqual(self.observe(False)["messages"], {})

    def test_temporary_absence_and_stale_counters_do_not_replay(self):
        first = self.observe(False)
        agent = self.agents.pop()
        away = self.observe(False, first)
        self.assertEqual(away, first)
        self.agents.append(dict(agent, completion_seq=0))
        stale = self.observe(False, away)
        self.assertEqual(stale, first)
        self.agents[0] = agent
        self.assertEqual(self.observe(False, stale), first)

    def test_ignores_invalid_counters(self):
        for sequence in [-1, True, "5"]:
            self.agents[0]["completion_seq"] = sequence
            with self.assertRaises(ValueError):
                self.observe()

    def test_stale_terminal_cannot_read_another_session(self):
        with patch.object(relay, "detect", return_value="other"), \
             patch.object(relay, "observation") as read, \
             patch.object(relay.sys, "stdin") as stdin:
            stdin.buffer.readline.return_value = b"{}"
            relay.watch(None, "tty", "default", True)
            read.assert_not_called()

    def test_only_fresh_final_replies_are_sent(self):
        append = self.transcript("codex")
        def complete(key, text):
            append(type="event_msg", payload={"type":"task_complete","turn_id":key,"last_agent_message":text})
        complete("a", "First answer")
        first = self.observe()
        self.assertEqual(first["messages"], {})
        self.assertTrue(first["keys"])
        self.agents[0]["completion_seq"] += 1
        second = self.observe(previous=first)
        self.assertEqual(second["messages"], {})
        complete("b", "Second answer")
        self.agents[0]["completion_seq"] += 1
        self.assertEqual(self.observe(previous=second)["messages"], {"w1:p1":"Second answer"})
        with patch.object(relay.time, "time", return_value=time.time()+600):
            complete("c", "Stale answer")
            self.assertEqual(self.advance(second)["messages"], {})

    def test_late_reply_matches_only_the_original_event(self):
        first = self.observe()
        waiting = {}
        agent = self.agents[0]
        agent.update(agent="codex",agent_session={"value":"example"})
        agent["completion_seq"] += 1
        self.agents.append({"pane_id":"w1:p2","completion_seq":1})
        with patch.object(relay.time, "time", return_value=100) as clock, \
             patch.object(relay, "final_reply", return_value=None) as read:
            pending = self.observe(previous=first,waiting=waiting)
            self.assertEqual(pending["panes"], {"w1:p1":7,"w1:p2":1})
            clock.return_value = 110
            # The transcript can be written seconds after the completion counter.
            read.return_value = ("turn",108,"The build passed.")
            sent = self.observe(previous=pending,waiting=waiting)
            self.assertEqual(sent["messages"],{"w1:p1":"The build passed."})
            self.assertFalse(waiting)
            self.assertFalse(self.observe(previous=sent,waiting=waiting)["messages"])
            agent["completion_seq"] += 1
            self.observe(previous=sent,waiting=waiting)
            agent["agent_session"]["value"] = "replacement"
            read.return_value = ("another",110,"Unrelated reply")
            changed = self.observe(previous=sent,waiting=waiting)
            self.assertFalse(changed["messages"])
            self.assertFalse(waiting)
            agent["completion_seq"] += 1
            read.return_value = None
            self.observe(previous=changed,waiting=waiting)
            clock.return_value += 13
            expired = self.observe(previous=changed,waiting=waiting)
            self.assertEqual(expired["panes"]["w1:p1"],10)
            self.assertFalse(waiting)

    def test_preview_is_bounded(self):
        first = self.observe()
        with patch.object(relay, "final_reply", return_value=("key",time.time(),"x"*800)):
            message = self.advance(first)["messages"]["w1:p1"]
            self.assertEqual(message, "x"*499 + "\u2026")

    def test_different_socket_never_sends_existing_reply(self):
        previous = self.observe()
        previous["generation"] = "previous-session"
        with patch.object(relay, "final_reply", return_value=("key",time.time(),"already here")):
            self.assertEqual(self.advance(previous)["messages"], {})

    def test_claude_text_omits_thinking_and_other_sessions(self):
        append = self.transcript("claude")
        first = self.observe()
        append(type="assistant",message={"role":"assistant","id":"end","stop_reason":"end_turn",
            "content":[{"type":"thinking","text":"private"},{"type":"text","text":"Done"}]})
        self.assertEqual(self.advance(first)["messages"], {"w1:p1":"Done"})

    def test_manual_launch_recognizes_command_menu_and_ignores_other_ttys(self):
        output="31 31 68 zsh -zsh\n68 68 68 herdr HERDR\n"
        with patch.object(relay.subprocess,"run",return_value=type("PS",(),{"stdout":output})()):
            self.assertEqual(relay.terminal_session("ttys001",31),"default")
            self.assertIsNone(relay.terminal_session("ttys001",93))

    def transcript(self, provider):
        root = Path(self.directory.name)
        sid = "01234567-89ab-7cde-8fab-0123456789ab"
        env = patch.dict(os.environ, {"CLAUDE_CONFIG_DIR":str(root),"CODEX_HOME":str(root)})
        env.start()
        self.addCleanup(env.stop)
        if provider == "claude":
            path = root/"projects"/"project"/f"{sid}.jsonl"
        else:
            path = root/"sessions"/f"rollout-test-{sid}.jsonl"
            with closing(sqlite3.connect(root/"state_5.sqlite")) as db, db:
                db.execute("CREATE TABLE threads (id TEXT PRIMARY KEY, rollout_path TEXT)")
                db.execute("INSERT INTO threads VALUES (?,?)", (sid,str(path)))
        path.parent.mkdir(parents=True)
        path.touch()
        self.agents[0].update(agent=provider,agent_session={"agent":provider,"kind":"id","value":sid})
        def append(**event):
            entry = {"timestamp":datetime.now(timezone.utc).isoformat(), "sessionId":sid, **event}
            with path.open("a") as out:
                out.write(json.dumps(entry)+"\n")
        return append

    def test_new_codex_turn_and_claude_tool_output_never_become_previews(self):
        append = self.transcript("codex")
        append(type="event_msg",payload={"type":"task_complete","turn_id":"prior","last_agent_message":"Older answer"})
        append(type="event_msg",payload={"type":"task_started","turn_id":"current"})
        append(type="response_item",payload={"type":"message","role":"assistant","phase":"commentary"})
        self.assertIsNone(relay.final_reply(self.agents[0]))
        append = self.transcript("claude")
        append(type="assistant",message={"id":"old","role":"assistant","stop_reason":"end_turn","content":[{"type":"text","text":"older"}]})
        append(type="user",message={"role":"user","content":"new prompt"})
        append(type="assistant",message={"role":"assistant","stop_reason":"tool_use","content":[{"type":"text","text":"progress"}]})
        self.assertIsNone(relay.final_reply(self.agents[0]))


if __name__ == "__main__":
    unittest.main()
