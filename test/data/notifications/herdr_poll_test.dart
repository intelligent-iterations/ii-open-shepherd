import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/herdr_alerts.dart';
import 'package:ii_open_shepherd/data/ssh/shell_connection.dart';
import 'package:ii_open_shepherd/domain/terminal_alert_source.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';

void main() {
  testWidgets(
    '10 second checks ignore unchanged counters, missing agents and old sessions',
    (t) async {
      var calls = 0;
      const first = CompletionFrame('a', {'w1:p1': 4}, {}, {});
      const next = CompletionFrame('a', {'w1:p1': 5}, {}, {});
      const restarted = CompletionFrame('b', {'w1:p1': 9}, {}, {});
      final frames = [
        first,
        first,
        const CompletionFrame('a', {}, {}, {}),
        next,
        next,
        first,
        restarted,
      ];
      final results = <String>[];
      CompletionFrame? last;
      final sub = pollCompletions(() async => frames[calls++], null).listen((
        event,
      ) {
        results.addAll(event.advancedSince(last));
        last = event;
      });
      await t.pump();
      await t.pump(const Duration(seconds: 9));
      expect(calls, 1);
      expect(results, isEmpty);
      await t.pump(const Duration(seconds: 1));
      expect(calls, 2);
      for (var i = 0; i < 5; i++) {
        await t.pump(const Duration(seconds: 10));
      }
      expect(calls, 7);
      expect(results, ['w1:p1']);
      unawaited(sub.cancel());
      await t.pump(const Duration(seconds: 20));
      expect(calls, 7);
    },
  );

  testWidgets(
    'slow SSH reads never overlap and replies after cancel are ignored',
    (t) async {
      final result = Completer<CompletionFrame>();
      var calls = 0;
      final sub = pollCompletions(() {
        calls++;
        return result.future;
      }, null).listen((_) => fail('disposed'));
      await t.pump(const Duration(seconds: 25));
      expect(calls, 1);
      unawaited(sub.cancel());
      result.complete(const CompletionFrame('a', {}, {}, {}));
      await t.pump();
    },
  );

  test(
    'CLI-only account gets Flutter tabs and agent states without Python',
    () {
      final snap = {
        'focused_tab_id': 'w1:t2',
        'layouts': [
          {'tab_id': 'w1:t2', 'focused_pane_id': 'w1:p2'},
        ],
        'workspaces': [
          {'workspace_id': 'w1', 'number': 1},
        ],
        'tabs': [
          {
            'workspace_id': 'w1',
            'tab_id': 'w1:t2',
            'number': 2,
            'label': 'Build',
          },
        ],
        'panes': [
          {
            'tab_id': 'w1:t2',
            'pane_id': 'w1:p2',
            'agent_status': 'working',
            'display_agent': 'Example',
            'cwd': '/private/path',
          },
        ],
      };
      final raw = directTabs(snap, '1:2:3');
      final view = HerdrTabs.parse(raw);
      expect(view.current?.focused?.id, 'w1:p2');
      expect(view.current?.activity, 'Working');
      expect(view.current?.agent, 'Example');
      expect(jsonDecode(raw)['active'], 'w1:t2');
      expect(raw, isNot(contains('/private/path')));
    },
  );
}
