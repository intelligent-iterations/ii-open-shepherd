// GENERATED CODE - DO NOT MODIFY BY HAND
// Edit host/relay_herdr.py, then run python3 tool/generate_herdr.py.
// This text runs over verified SSH for configured or detected Herdr sessions.
const herdrSource = r'''
#!/usr/bin/env python3
"""Bundled, per-connection Herdr plugin. Runs as the SSH user, using only Python 3."""
import base64, hashlib, hmac, ipaddress
from contextlib import closing
from datetime import datetime, timezone
import json, os
from pathlib import Path
import re, select, shlex, shutil, socket, sqlite3, subprocess, sys, time

STATE = Path.home() / ".local/share/relay-terminal"


def database(path):
    # Bind auxiliary SSH channels to this login's tty. No messages or phone credentials.
    db = sqlite3.connect(path, timeout=3)
    db.execute("""CREATE TABLE IF NOT EXISTS terminals (
        id TEXT PRIMARY KEY, tty TEXT NOT NULL, pid INTEGER NOT NULL, created INTEGER NOT NULL
    )""")
    return db


def herdr_rpc(path, method, params):
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(3)
        client.connect(str(path))
        request = {"id":"relay", "method":method, "params":params}
        client.sendall(json.dumps(request).encode() + b'\n')
        with client.makefile("rb") as stream:
            message = json.loads(stream.readline(2_000_000))
        return message["result"]

def snapshot(path):
    return herdr_rpc(path, "agent.list", {})["agents"]

def session_socket(session):
    if session == "default":
        return Path.home()/".config/herdr/herdr.sock"
    return Path.home()/".config/herdr/sessions"/session/"herdr.sock"


def pane_columns(layout):
    # Peak number of visible rectangles sharing a row, including nested splits.
    edges = []
    for cell in layout.get("panes", []):
        rect = cell.get("rect") or {}
        if "y" in rect and rect.get("width", 0) > 0 and rect.get("height", 0) > 0:
            edges.extend([(rect["y"], 1), (rect["y"] + rect["height"], -1)])
    count, peak = 0, 1
    for _, delta in sorted(edges):
        count += delta
        peak = max(peak, count)
    return min(4, peak)


def mobile_tabs(state, generation=None):
    workspaces = {w["workspace_id"]: w.get("label") or f"Workspace {w['number']}" for w in state["workspaces"]}
    active_panes = {layout["tab_id"]: layout.get("focused_pane_id") for layout in state["layouts"]}
    panes = {p["pane_id"]:p for p in state["panes"]}
    layouts = {v["tab_id"]: v for v in state["layouts"]}
    positions = {}
    for layout in state["layouts"]:
        area = layout.get("area") or {}
        for cell in layout.get("panes", []):
            rect = cell.get("rect") or {}
            if area.get("width", 0) > 0 and rect.get("width", 0) > 0:
                center = rect.get("x", 0) - area.get("x", 0) + rect["width"] / 2
                positions[cell["pane_id"]] = round(center / area["width"], 4)
    agents, children, order = {}, {}, {a.get("pane_id"): a for a in state.get("agents") or []}
    for pane in state["panes"]:
        name = pane.get("display_agent") or pane.get("agent")
        status = pane.get("agent_status") or "unknown"
        pid, tab = pane["pane_id"], pane.get("tab_id")
        siblings = children.setdefault(tab, [])
        label = pane.get("label") or name or f"Pane {len(siblings)+1}"
        siblings.append({"id":pid, "label":label[:100], "state":status,
                         "center":positions.get(pid), "active":pid == active_panes.get(tab)})
        if not name and status == "unknown":
            continue
        agents.setdefault(pane.get("tab_id"), []).append({
            "name": (name or "Agent")[:40], "state": status, "paneId": pid,
            "focused": pane.get("focused", False), "changed": order.get(pid, {}).get("state_change_seq"),
            "finished": order.get(pid, {}).get("completion_seq"),
        })
    tabs = []
    for tab in state["tabs"]:
        tid, wid = tab["tab_id"], tab["workspace_id"]
        pane = panes.get(active_panes.get(tid), {})
        directory = Path(pane.get("foreground_cwd") or pane.get("cwd") or "").name
        label = tab.get("label") or ""
        if not label or label.casefold() in (str(tab["number"]), f"tab {tab['number']}"):
            label = pane.get("label") or directory or f"Tab {tab['number']}"
        group = agents.get(tid, [])
        status = tab.get("agent_status") or "unknown"
        group.sort(key=lambda row: (row["state"] != status, not row["focused"]))
        tabs.append({"id":tid, "workspaceId":wid, "workspace":workspaces[wid][:128],
                     "label":label[:160], "folder":directory[:120], "agents":group,
                     "agent":group[0]["name"] if group else (pane.get("agent") or "")[:40],
                     "columns":pane_columns(layouts.get(tid, {})),
                     "panes":children.get(tid, []), "zoomed":bool(layouts.get(tid, {}).get("zoomed")),
                     "state":status, "number":tab["number"]})
    return {"active":state.get("focused_tab_id"), "tabs":tabs, "generation":generation}


def socket_generation(path):
    stat = path.stat()
    return f"{stat.st_dev}:{stat.st_ino}:{stat.st_ctime_ns}"


def focus_completion(db, terminal, session, generation, pane):
    """A pane follows its tab across renames and reordering. Never use a tab number."""
    if (not valid_name(session) or not re.fullmatch(r"w[0-9A-Za-z]+:p[0-9A-Za-z]+", pane)
            or detect(db, terminal) != session):
        raise ValueError("Invalid destination")
    path = session_socket(session)
    if socket_generation(path) != generation:
        raise ValueError("Herdr session restarted")
    # Herdr rejects a missing pane and focuses the enclosing workspace and tab.
    result = herdr_rpc(path, "pane.focus", {"pane_id": pane})["pane"]
    if result["pane_id"] != pane or not result["focused"]:
        raise ValueError("Pane not focused")
    return result["tab_id"]


def navigate(db, terminal, session, target=None):
    row = db.execute("SELECT tty,pid FROM terminals WHERE id=?", (terminal,)).fetchone()
    if not row or not valid_name(session) or terminal_session(*row) != session:
        raise ValueError("This terminal is no longer showing that Herdr session")
    path = session_socket(session)
    if target is not None:
        if not re.fullmatch(r"w[0-9A-Za-z]+:t[0-9A-Za-z]+", target):
            raise ValueError("Invalid Herdr tab")
        herdr_rpc(path, "tab.focus", {"tab_id":target})
    state = herdr_rpc(path, "session.snapshot", {})["snapshot"]
    return mobile_tabs(state, socket_generation(path))


def control(db, terminal, session, generation, request):
    """Only typed actions on the verified foreground session, never shell text."""
    if not valid_name(session) or detect(db, terminal) != session:
        raise ValueError("Inactive terminal")
    path = session_socket(session)
    if socket_generation(path) != generation:
        raise ValueError("Session changed")
    state = herdr_rpc(path, "session.snapshot", {})["snapshot"]
    method, target = request["action"], request.get("target")
    allowed = {"workspace.create", "workspace.focus", "workspace.close", "workspace.rename",
               "tab.create", "tab.focus", "tab.close", "tab.rename", "pane.split",
               "pane.focus", "pane.rename", "pane.close", "pane.read", "pane.zoom"}
    if method not in allowed:
        raise ValueError("Unsupported action")
    params = {}
    if method != "workspace.create":
        kind = "workspace" if method == "tab.create" else method.split(".")[0]
        field = kind + "_id"
        match = next((item for item in state[kind+"s"] if item[field] == target), None)
        if not match:
            raise ValueError("Missing target")
        params[field] = target
    if method.endswith(".rename") or method.endswith(".create"):
        label = request.get("label", "").strip()
        if not label or len(label) > 80 or not label.isprintable():
            raise ValueError("Invalid label")
        params["label"] = label
    if method.endswith(".create"):
        params["focus"] = True
    if method == "pane.split":
        if request.get("direction") not in ("right", "down"):
            raise ValueError("Invalid split")
        params = {"target_pane_id":target, "direction":request["direction"], "focus":True}
    if method == "pane.zoom":
        params["mode"] = "toggle"
    if method.endswith(".close"):
        # Bind the confirmation to the set of panes that would be terminated.
        affected = sorted(p["pane_id"] for p in state["panes"] if p[field] == target)
        if not affected or affected != sorted(request.get("panes", [])):
            raise ValueError("Layout changed")
    if method == "pane.read":
        count = request.get("lines", 300)
        if count not in (300, 1500):
            raise ValueError("Invalid history size")
        params.update(source="recent_unwrapped", lines=count, format="text", strip_ansi=True)
    if socket_generation(path) != generation:
        raise ValueError("Session changed")
    answer = herdr_rpc(path, method, params)
    if method == "pane.read":
        read = answer["read"]
        if read["pane_id"] != target:
            raise ValueError("Unexpected pane")
        text = re.sub(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]", "", read["text"])
        return {"text":text[-100000:], "more":bool(read.get("truncated") or len(text)>100000
                or text.count("\n") >= count-1)}
    return {"ok":True}


def transcript_path(provider, session_id):
    if provider == "claude":
        root = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home()/".claude")/"projects"
        return next((p for p in root.glob(f"*/{session_id}.jsonl")
                     if p.resolve().is_relative_to(root.resolve())), None)
    home = Path(os.environ.get("CODEX_HOME") or Path.home()/".codex")
    root = (home/"sessions").resolve()
    index = home/"state_5.sqlite"
    if index.is_file():
        with closing(sqlite3.connect(index.as_uri()+"?mode=ro", uri=True, timeout=0.2)) as db:
            row = db.execute("SELECT rollout_path FROM threads WHERE id=? LIMIT 1", (session_id,)).fetchone()
        if row and row[0]:
            path = Path(row[0]).resolve()
            if path.is_relative_to(root) and path.name.endswith(f"-{session_id}.jsonl") and path.is_file():
                return path
    # Codex session IDs are UUIDv7, so an unindexed rollout needs one date directory.
    if session_id[14] == "7":
        started = int(session_id.replace("-", "")[:12], 16)/1000
        folder = datetime.fromtimestamp(started, timezone.utc).strftime("%Y/%m/%d")
        return next((p for p in (root/folder).glob(f"rollout-*-{session_id}.jsonl")
                     if p.resolve().is_relative_to(root)), None)


def final_reply(agent):
    session = agent.get("agent_session") or {}
    provider, sid = session.get("agent"), session.get("value")
    if (provider not in ("codex", "claude") or agent.get("agent") != provider
            or session.get("kind") != "id" or not isinstance(sid, str)
            or not re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", sid)):
        return None
    try:
        path = transcript_path(provider, sid)
        if path is None:
            return None
        with path.open("rb") as source:
            offset = max(0, source.seek(0, os.SEEK_END) - 1024*1024)
            source.seek(offset)
            if offset:
                source.readline(1024*1024)
            lines = source.read(1024*1024).splitlines()
        newest_first = iter(reversed(lines))
        for line in newest_first:
            entry = json.loads(line)
            kind = entry.get("type")
            if provider == "codex":
                event = entry.get("payload") or {}
                if kind == "event_msg" and event.get("type") == "task_complete":
                    text, key = event.get("last_agent_message"), event.get("turn_id")
                elif (kind == "event_msg" and event.get("type") in ("task_started", "turn_aborted")
                      or kind == "response_item" and event.get("role") in ("user", "assistant")):
                    return None
                else:
                    continue
            else:
                if (entry.get("sessionId") != sid or entry.get("isSidechain") or entry.get("isMeta")
                        or entry.get("isCompactSummary")):
                    continue
                if kind == "user":
                    return None
                if kind != "assistant":
                    continue
                message = entry.get("message") or {}
                if message.get("role") != "assistant" or message.get("stop_reason") not in ("end_turn", "stop_sequence"):
                    return None
                parts = message.get("content") or []
                text = "\n".join(p["text"] for p in parts if p.get("type") == "text" and isinstance(p.get("text"),str))
                key = message.get("id") or entry.get("uuid")
                # Claude can persist separate visible blocks of one response in separate rows.
                if key and message.get("id"):
                    blocks = [text] if text else []
                    for earlier_line in newest_first:
                        try:
                            earlier = json.loads(earlier_line)
                        except ValueError:
                            break
                        if earlier.get("sessionId") != sid or earlier.get("isSidechain") or earlier.get("isMeta"):
                            continue
                        if earlier.get("type") not in ("user", "assistant"):
                            continue
                        part_message = earlier.get("message") or {}
                        if earlier["type"] == "user" or part_message.get("id") != key:
                            break
                        visible = [p["text"] for p in part_message.get("content", [])
                                   if p.get("type") == "text" and isinstance(p.get("text"),str)]
                        if visible:
                            blocks.append("\n".join(visible))
                    text = "\n".join(reversed(blocks))
            if isinstance(text, str) and text.strip() and key:
                stamp = datetime.fromisoformat(entry["timestamp"].replace("Z", "+00:00")).timestamp()
                return f"{sid}/{key}", stamp, text
            return None
    except (OSError, ValueError, KeyError, TypeError, AttributeError, OverflowError, sqlite3.Error):
        return None


PREVIEW_WAIT = 12


def observation(session, previews, previous, waiting=None):
    """Relay's pending replies are scoped to this live SSH channel."""
    path = session_socket(session)
    generation = socket_generation(path)
    same = previous.get("generation") == generation
    counts = previous.get("panes", {}) if same else {}
    prior = previous.get("keys", {}) if same else {}
    agents = snapshot(path)
    if len(agents) > 256:
        raise ValueError("Too many agents")
    counters, keys, messages = {}, {}, {}
    pending = {}
    now = time.time()
    for agent in agents:
        pane = agent["pane_id"]
        seq = agent.get("completion_seq") or 0
        if not re.fullmatch(r"w[0-9A-Za-z]+:p[0-9A-Za-z]+", pane) or len(pane) > 64:
            raise ValueError("Invalid pane")
        if type(seq) is not int or seq < 0:
            raise ValueError("Invalid completion sequence")
        old = counts.get(pane, 0)
        counters[pane] = max(old, seq)
        if not previews:
            continue
        key = prior.get(pane)
        advanced = same and seq > old
        identity = agent.get("agent_session") or {}
        event = (generation, pane, seq)
        source = (agent.get("agent"), identity.get("value"))
        expected, started = (waiting or {}).get(event, (source, now))
        # Never attach a replacement session's reply to an earlier turn.
        if not same or (advanced and source == expected):
            reply = final_reply(agent)
            if reply:
                digest = hashlib.sha256(reply[0].encode()).hexdigest()
                if advanced and digest != key and started - 90 <= reply[1] <= min(now, started + PREVIEW_WAIT) + 1:
                    text = reply[2]
                    messages[pane] = text if len(text) <= 500 else text[:499] + "\u2026"
                key = digest
            if (advanced and waiting is not None and pane not in messages
                    and source[0] in ("codex", "claude") and source[1]
                    and now - started < PREVIEW_WAIT):
                pending[event] = (source, started)
                counters[pane] = old  # Keep other panes moving while this log flushes.
        if key:
            keys[pane] = key
    for pane, seq in counts.items():
        if len(counters) == 256:
            break
        if pane not in counters:
            counters[pane] = seq
            if previews and pane in prior:
                keys[pane] = prior[pane]
    if waiting is not None:
        seen = {agent["pane_id"] for agent in agents}
        pending.update((k,v) for k,v in waiting.items() if same and k[1] in counters and k[1] not in seen)
        waiting.clear()
        waiting.update(pending)
    return {"generation": generation, "panes": counters, "messages": messages, "keys": keys}


def subscribe(path, panes):
    """Ask Herdr to wake us when one of this session's panes changes state."""
    stream = socket.socket(socket.AF_UNIX)
    try:
        stream.settimeout(3)
        stream.connect(str(path))
        request = {"id": "watch", "method": "events.subscribe", "params": {
            "subscriptions": [{"type": "pane.agent_status_changed", "pane_id": pane}
                              for pane in sorted(panes)]}}
        stream.sendall(json.dumps(request).encode() + b"\n")
        with stream.makefile("rb", buffering=0) as response:
            start = json.loads(response.readline(4096))
        if start.get("result", {}).get("type") != "subscription_started":
            raise ValueError("No lifecycle subscription")
        return stream
    except (OSError, ValueError):
        stream.close()
        return None


def watch(db, terminal, session, previews=None):
    """Status mode reads only the session snapshot, never agent history, replies or transcripts."""
    status_only = previews is None
    config = {} if status_only else json.loads(sys.stdin.buffer.readline(65536))
    path = session_socket(session)
    previous = None
    last_write = next_refresh = 0
    events = None
    panes = set()
    waiting = {}
    try:
        while True:
            now = time.monotonic()
            info = None
            if now >= next_refresh:
                if detect(db, terminal) != session:
                    return
                info = herdr_rpc(path, "session.snapshot", {})["snapshot"]
                current = {p["pane_id"] for p in info["panes"]}
                if current != panes or events is None:
                    if events is not None:
                        events.close()
                    panes = current
                    events = subscribe(path, panes) if 0 < len(panes) <= 256 else None
                next_refresh = now + 10
            if status_only:
                info = info or herdr_rpc(path, "session.snapshot", {})["snapshot"]
                state = mobile_tabs(info, socket_generation(path))
                changed = state != previous
            else:
                state = observation(session, previews, previous or config, waiting)
                changed = (previous is None or previous["generation"] != state["generation"]
                           or previous["panes"] != state["panes"])
            if changed or now - last_write >= 15:
                print(json.dumps(state, ensure_ascii=False, separators=(",", ":")), flush=True)
                last_write = now
            previous = state
            # Periodic reconciliation also covers newly created panes and older
            # Herdr versions. The SSH client closes stdin to unsubscribe.
            watch_fds = [sys.stdin.buffer] + ([events] if events else [])
            ready = select.select(watch_fds, [], [], 2)[0]
            if sys.stdin.buffer in ready:
                return
            if events in ready and not events.recv(65536):
                events.close()
                events = None
                next_refresh = 0
    finally:
        if events is not None:
            events.close()

def valid_name(name):
    return isinstance(name, str) and re.fullmatch(r"[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,63}",name)


def terminal_session(tty, owner):
    fields = "pid=,pgid=,tpgid=,comm=,args=" if sys.platform.startswith("linux") else "pid=,pgid=,tpgid=,ucomm=,args="
    result = subprocess.run(["/bin/ps","-t",tty,"-o",fields],
                            capture_output=True,text=True,errors="replace",timeout=3)
    rows = [line.split(None,4) for line in result.stdout.splitlines()]
    if not any(r and r[0] == str(owner) for r in rows):
        return None
    for row in rows:
        if len(row)!=5 or row[1]!=row[2] or row[3].lower()!="herdr":
            continue
        args=shlex.split(row[4])[1:]
        if not args:
            return "default"
        if len(args)==2 and args[0]=="--session" and valid_name(args[1]):
            return args[1]
        if len(args)==3 and args[:2]==["session","attach"] and valid_name(args[2]):
            return args[2]
    return None


def detect(db, terminal):
    row = db.execute("SELECT tty,pid FROM terminals WHERE id=?", (terminal,)).fetchone()
    return terminal_session(*row) if row else None


def register(db, terminal, tty, pid):
    now = int(time.time())
    with db:
        db.execute("DELETE FROM terminals WHERE created<?", (now-7*86400,))
        db.execute("INSERT OR REPLACE INTO terminals(id,tty,pid,created) VALUES(?,?,?,?)",
                   (terminal, tty, pid, now))


def open_shell(db, terminal, resume, generation=None, start=False):
    if resume:
        path = session_socket(resume)
        try:
            if not path.is_socket() or (generation and socket_generation(path) != generation):
                resume = None
        except OSError:
            resume = None
    register(db, terminal, os.path.relpath(os.ttyname(0), "/dev"), os.getpid())
    db.close()
    profile=Path.home()/".config/herdr/relay-phone.toml"
    if profile.is_file():
        os.environ["HERDR_CONFIG_PATH"]=str(profile)
    if not resume and start and not generation:
        # Never recreate a deleted named session. Start the default session.
        resume = "default"
    if resume:
        herdr=shutil.which("herdr") or next((str(p) for p in (Path.home()/".local/bin/herdr", Path("/opt/homebrew/bin/herdr"), Path("/usr/local/bin/herdr")) if p.is_file()), None)
        if herdr:
            try:
                subprocess.run([herdr] if resume=="default" else [herdr,"--session",resume])
            except OSError:
                print("Could not launch Herdr. Opening your shell.", flush=True)
        elif start:
            print("Herdr is unavailable. Opening your shell.", flush=True)
    shell=os.environ.get("SHELL") or "/bin/sh"
    os.execv(shell, ["-"+Path(shell).name])


def known_tailnet_hosts(status, lines):
    """Return online peers that this SSH account already knows, without probing other devices."""
    plain, hashed = set(), []
    for line in lines:
        fields = line.split()
        if len(fields) < 3 or fields[0].startswith(("#", "@")):
            continue
        for name in fields[0].split(","):
            if name.startswith("|1|"):
                try:
                    _, _, salt, digest = name.split("|")
                    hashed.append((base64.b64decode(salt, validate=True), base64.b64decode(digest, validate=True)))
                except ValueError:
                    continue
            else:
                plain.add(name.lower())
    hosts = []
    for peer in (status.get("Peer") or {}).values():
        if not peer.get("Online") or peer.get("Expired"):
            continue
        addresses = [ip for ip in peer.get("TailscaleIPs", [])
                     if ipaddress.ip_address(ip) in ipaddress.ip_network("100.64.0.0/10")]
        if not addresses:
            continue
        dns = peer.get("DNSName", "").rstrip(".").lower()
        aliases = {addresses[0]}
        if dns:
            aliases.update((dns, dns.split(".")[0]))
        trusted = not plain.isdisjoint(aliases) or any(
            hmac.compare_digest(hmac.digest(salt, alias.encode(), "sha1"), digest)
            for alias in aliases for salt, digest in hashed)
        if trusted:
            hosts.append({"name": dns.split(".")[0] or addresses[0], "host": addresses[0], "port": 22})
    return sorted(hosts, key=lambda host: host["name"])[:24]


def discover_tailnet_hosts():
    executable = shutil.which("tailscale") or next((str(path) for path in (
        Path("/opt/homebrew/bin/tailscale"), Path("/usr/local/bin/tailscale"),
        Path("/Applications/Tailscale.app/Contents/MacOS/Tailscale")) if path.is_file()), "tailscale")
    with (Path.home()/".ssh/known_hosts").open("rb") as known:
        lines = known.read(512*1024).decode("utf-8", "replace").splitlines()
    result = subprocess.run([executable, "status", "--json"], capture_output=True, timeout=4, check=True)
    return known_tailnet_hosts(json.loads(result.stdout), lines)

def main():
    original_mask = os.umask(0o077)
    args=sys.argv[1:]
    command=args[0] if args else ""
    if args == ["hosts"]:
        try:
            print(json.dumps(discover_tailnet_hosts()))
        except (OSError, ValueError, subprocess.SubprocessError):
            print("[]")
        return
    if args == ["protocol"]:
        if sys.version_info < (3, 9) or not os.access("/bin/ps", os.X_OK):
            return
        STATE.mkdir(parents=True, exist_ok=True, mode=0o700)
        with closing(database(STATE / "terminals.sqlite")) as db:
            # Fail before replacing the shell when the registry is read-only.
            db.execute("BEGIN IMMEDIATE")
            db.rollback()
        print("relay-local-v1")
        return
    if len(args) < 2 or not re.fullmatch("[0-9a-f]{32}", args[1]):
        raise ValueError("Invalid terminal")
    STATE.mkdir(parents=True, exist_ok=True, mode=0o700)
    with closing(database(STATE / "terminals.sqlite")) as db:
        if command == "detect" and len(args) == 2:
            session = detect(db, args[1])
            if session:
                print(session, socket_generation(session_socket(session)))
            return
        if command == "bind" and len(args) == 5:
            _, terminal, name, tty, pid = args
            if (not valid_name(name) or not re.fullmatch(r"tty[a-zA-Z0-9]+|pts/\d+", tty)
                    or not pid.isdigit() or terminal_session(tty, int(pid)) != name):
                raise ValueError("Unverified foreground terminal")
            generation = socket_generation(session_socket(name))
            register(db, terminal, tty, int(pid))
            print(generation)
            return
        if len(args) > 2 and not valid_name(args[2]):
            raise ValueError("Invalid session name")
        if command in ("shell", "shell-start") and len(args) in (2, 3, 4):
            os.umask(original_mask)
            open_shell(db, args[1], args[2] if len(args) >= 3 else None, args[3] if len(args) == 4 else None, start=command == "shell-start")
        elif command == "control" and len(args) == 4:
            request = json.loads(sys.stdin.buffer.readline(65536))
            print(json.dumps(control(db, *args[1:], request), ensure_ascii=False))
        elif command == "focus" and len(args) == 5:
            print(focus_completion(db, *args[1:]))
        elif command == "status" and len(args) == 3:
            watch(db, *args[1:])
        elif command == "tabs" and len(args) in (3, 4):
            print(json.dumps(navigate(db, *args[1:]), separators=(",", ":")))
        elif command == "watch" and len(args) == 4 and args[3] in ("basic", "preview"):
            watch(db, args[1], args[2], args[3] == "preview")
        else:
            raise ValueError("Unknown operation")


if __name__ == "__main__":
    main()
''';
