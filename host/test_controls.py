import unittest
from unittest.mock import patch

import relay_herdr as plugin


class ControlTests(unittest.TestCase):
    def setUp(self):
        self.layout = {
            "focused_tab_id": "w1:t1",
            "workspaces": [{"workspace_id": "w1", "number": 1}],
            "tabs": [{"workspace_id": "w1", "tab_id": "w1:t1", "number": 1}],
            "layouts": [{"tab_id": "w1:t1", "focused_pane_id": "w1:p2",
                         "area": {"x": 0, "width": 120},
                         "panes": [{"pane_id": "w1:p1", "rect": {"x": 0, "width": 60}},
                                   {"pane_id": "w1:p2", "rect": {"x": 60, "width": 60}}]}],
            "panes": [{"workspace_id": "w1", "tab_id": "w1:t1", "pane_id": "w1:p1"},
                      {"workspace_id": "w1", "tab_id": "w1:t1", "pane_id": "w1:p2",
                       "label": "Build", "agent_status": "working", "tokens": {"details": "private"}}],
        }
        self.calls = []

    def invoke(self, request, generation="1:2:3", session="example"):
        def rpc(path, method, params):
            if method == "session.snapshot":
                return {"snapshot": self.layout}
            self.calls.append((method, params))
            return {"read": {"pane_id": "w1:p1", "text": "\x00" + "a"*120000 + "\nOK\x07"}}
        with patch.object(plugin, "herdr_rpc", side_effect=rpc), \
             patch.object(plugin, "detect", return_value="example"), \
             patch.object(plugin, "socket_generation", return_value="1:2:3"):
            return plugin.control(None, "tty", session, generation, request)

    def test_geometry_and_metadata_without_output(self):
        view = plugin.mobile_tabs(self.layout, "1:2:3")
        panes = view["tabs"][0]["panes"]
        self.assertEqual([x["center"] for x in panes], [.25, .75])
        self.assertTrue(panes[1]["active"])
        self.assertNotIn("private", str(view))
        self.assertEqual(view["generation"], "1:2:3")

    def test_columns_only_count_splits_that_overlap_vertically(self):
        def cell(y, height):
            return {"rect": {"y":y, "x":0, "height":height, "width":40}}
        for cells, count in (([],1), ([{}],1), ([cell(0,10),cell(10,10)],1),
                             ([cell(0,20),cell(0,10),cell(11,9)],2),
                             ([cell(0,20)]*6,4)):
            self.assertEqual(plugin.pane_columns({"panes":cells}),count)

    def test_actions_only_apply_to_the_registered_session(self):
        request = {"action": "pane.focus", "target": "w1:p1"}
        for extra in [{"session": "elsewhere"}, {"generation": "11:22:33"}]:
            with self.assertRaises(ValueError):
                self.invoke(request, **extra)
        for modified in [{"action": "pane.run"}, {"target": "w1:p9"},
                         {"action": "pane.split", "direction": "invalid"},
                         {"action": "pane.rename", "label": "bad\nlabel"}]:
            with self.assertRaises(ValueError):
                self.invoke({**request, **modified})
        self.assertEqual(self.calls, [])

    def test_labels_are_data_and_cannot_set_extra_arguments(self):
        label = "O'Hara · $HOME"
        self.invoke({"action": "tab.create", "target": "w1", "label": label,
                     "env": {"unexpected": "test"}, "cwd": "other"})
        self.assertEqual(self.calls, [("tab.create", {"workspace_id": "w1", "label": label, "focus": True})])

    def test_close_requires_exact_pane_set(self):
        for kind, target in [("workspace", "w1"), ("tab", "w1:t1")]:
            request = {"action": kind+".close", "target": target, "panes": ["w1:p2"]}
            with self.assertRaises(ValueError):
                self.invoke(request)
            self.assertEqual(self.calls, [])
            self.invoke({**request, "panes": ["w1:p2", "w1:p1"]})
            self.assertEqual(self.calls.pop(), (kind+".close", {kind+"_id": target}))

    def test_read_is_explicit_bounded_text_and_does_not_focus(self):
        data = self.invoke({"action": "pane.read", "target": "w1:p1"})
        self.assertTrue(data["more"])
        self.assertTrue(data["text"].endswith("\nOK"))
        self.assertEqual(len(data["text"]), 100000)
        self.assertEqual(self.calls, [("pane.read", {"pane_id": "w1:p1", "source": "recent_unwrapped",
                                                     "lines": 300, "format": "text", "strip_ansi": True})])
        with self.assertRaises(ValueError):
            self.invoke({"action": "pane.read", "target": "w1:p1", "lines": 99999999})
        with self.assertRaises(ValueError):
            self.invoke({"action": "pane.read", "target": "w1:p2"})
