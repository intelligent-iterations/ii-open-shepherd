import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/core/theme.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object> tab(
  int n,
  String label,
  List<String> states, {
  bool other = false,
  List<int?> finished = const [],
}) {
  final id = other ? 'w2' : 'w1';
  return {
    'id': '$id:t$n',
    'number': n,
    'workspaceId': id,
    'workspace': other ? 'Studio' : 'Mobile',
    'label': label,
    'folder': 'relay',
    'agent': '',
    'state': 'unknown',
    'panes': [
      for (final (i, state) in states.indexed)
        {
          'id': '$id:p$n$i',
          'label': i == 0 ? 'Editor' : 'Tests',
          'state': state,
          'active': i == 0,
        },
    ],
    'agents': [
      for (final (i, state) in states.indexed.toList().reversed)
        if (state != 'unknown')
          {
            'paneId': '$id:p$n$i',
            'name': i == 0 ? 'Builder' : 'Reviewer',
            'state': state,
            'changed': finished.elementAtOrNull(i) ?? n * 10 + i,
            'finished': finished.elementAtOrNull(i),
          },
    ],
  };
}

String snapshot({
  String state = 'blocked',
  bool studio = true,
  String? active,
}) => jsonEncode({
  'generation': '1:2:3',
  'active': active ?? 'w1:t1',
  'tabs': [
    tab(1, 'Onboarding', ['working']),
    tab(2, 'Release', ['done']),
    tab(3, 'Server', ['unknown']),
    if (studio) tab(1, 'Preview', ['idle', state], other: true),
  ],
});

Future<void> mount(
  WidgetTester tester, {
  Stream<String>? feed,
  HerdrAction? act,
  SharedPreferences? prefs,
  List<String>? selections,
  String Function()? load,
  double width = 375,
  double height = 760,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRelayTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: Scaffold(
        appBar: AppBar(
          leading: const Icon(Icons.close),
          titleSpacing: 0,
          actions: const [
            IconButton(onPressed: null, icon: Icon(Icons.notifications)),
          ],
          title: HerdrNavigation(
            preferences: prefs,
            load: (target) async {
              if (target != null) selections?.add(target);
              return load?.call() ?? snapshot(active: target);
            },
            statuses: feed == null ? null : () => feed,
            act: act,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

/// Section titles from top to bottom, each with the row titles beneath it.
Map<String, List<String>> agentSections(WidgetTester t) {
  final items = <(double, String, bool)>[
    for (final e
        in find
            .byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith('agents:'),
            )
            .evaluate())
      (
        t.getTopLeft(find.byKey(e.widget.key!)).dy,
        (e.widget.key! as ValueKey<String>).value.substring(7),
        true,
      ),
    for (final e in find.byType(ListTile).evaluate())
      (
        t.getTopLeft(find.byWidget(e.widget)).dy,
        t
            .widget<Text>(
              find
                  .descendant(
                    of: find.byWidget(e.widget),
                    matching: find.byType(Text),
                  )
                  .first,
            )
            .data!,
        false,
      ),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  final sections = <String, List<String>>{};
  String? current;
  for (final (_, text, header) in items) {
    if (header) {
      sections[current = text] = [];
    } else {
      sections[current]!.add(text);
    }
  }
  return sections;
}

/// The section above a row, found by its pane ID or its title.
String? sectionOf(WidgetTester t, String row) {
  final target = find.byKey(ValueKey(row)).evaluate().isNotEmpty
      ? find.byKey(ValueKey(row))
      : find.widgetWithText(ListTile, row);
  final y = t.getTopLeft(target).dy;
  String? best;
  var bestY = double.negativeInfinity;
  for (final e
      in find
          .byWidgetPredicate(
            (w) =>
                w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('agents:'),
          )
          .evaluate()) {
    final top = t.getTopLeft(find.byKey(e.widget.key!)).dy;
    if (top < y && top > bestY) {
      bestY = top;
      best = (e.widget.key! as ValueKey<String>).value.substring(7);
    }
  }
  return best;
}

bool unread(WidgetTester t, String pane) => find
    .descendant(of: find.byKey(ValueKey(pane)), matching: find.byType(Badge))
    .evaluate()
    .isNotEmpty;

bool order(WidgetTester t, List<String> panes) {
  final ys = [for (final p in panes) t.getTopLeft(find.byKey(ValueKey(p))).dy];
  return [
    for (var i = 1; i < ys.length; i++) ys[i - 1] < ys[i],
  ].every((x) => x);
}

void main() {
  test(
    'tab status comes from the most urgent pane, including background panes',
    () {
      for (final (states, status, icon) in [
        (['working', 'blocked'], 'Blocked', Icons.pan_tool_outlined),
        (['done', 'working'], 'Working', Icons.bolt_rounded),
        (['idle', 'done'], 'Done', Icons.check_circle_outline_rounded),
        (['unknown', 'idle'], 'Idle', Icons.pause_circle_outline_rounded),
        (['unknown'], 'Shell', Icons.terminal_rounded),
      ]) {
        final item = HerdrTab(tab(1, 'Tasks', states));
        expect(item.activity, status);
        expect(item.rollup.icon, icon);
      }
    },
  );

  testWidgets('workspace choice stays local and flat tabs persist on reopen', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final selections = <String>[];
    await mount(t, prefs: prefs, selections: selections);
    await tap(t, find.byTooltip('Browse Herdr tabs'));
    expect(find.text('Preview'), findsNothing);
    await tap(t, find.text('Studio'));
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Server'), findsNothing);
    await tap(t, find.byTooltip('Back to workspaces'));
    expect(selections, isEmpty);
    await tap(t, find.text('All tabs'));
    expect(find.text('Studio · Tab 1 · relay'), findsOneWidget);
    await tap(t, find.text('Preview'));
    expect(selections, ['w2:t1']);
    await t.pumpWidget(const SizedBox.shrink());
    await prefs.reload();
    await mount(t, prefs: prefs);
    await tap(t, find.byTooltip('Browse Herdr tabs'));
    expect(find.text('Preview'), findsOneWidget);
    await tap(t, find.text('Workspaces'));
    expect(find.text('Preview'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'live status moves between views and clears a removed workspace',
    (t) async {
      final feed = StreamController<String>();
      addTearDown(feed.close);
      await mount(t, feed: feed.stream);
      feed.add(snapshot());
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Browse Herdr tabs'));
      await tap(t, find.text('Studio'));
      expect(find.byIcon(Icons.pan_tool_outlined), findsOneWidget);
      expect(find.text('Blocked'), findsOneWidget);
      await tap(t, find.text('Agents · 2'));
      expect(sectionOf(t, 'w2:p11'), 'Needs input');
      expect(unread(t, 'w2:p11'), isFalse);
      feed.add(snapshot(state: 'done'));
      await t.pumpAndSettle();
      expect(sectionOf(t, 'w2:p11'), 'Recently finished');
      expect(unread(t, 'w2:p11'), isTrue);
      expect(find.byKey(const ValueKey('agents:Needs input')), findsNothing);
      expect(find.text('Agents · 1'), findsOneWidget);
      await tap(t, find.text('Tabs'));
      expect(find.text('Preview'), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsOneWidget);
      feed.add(snapshot(studio: false));
      await t.pumpAndSettle();
      expect(find.text('Workspaces'), findsOneWidget);
      expect(find.text('Preview'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'agent output and focus use the background pane ID in a split tab',
    (t) async {
      final calls = <Map<String, Object>>[];
      final selections = <String>[];
      await mount(
        t,
        selections: selections,
        act: (generation, request) async {
          expect(generation, '1:2:3');
          calls.add(request);
          return {'ok': true, 'text': 'Reviewing tests'};
        },
      );
      await tap(t, find.byTooltip('View agents'));
      expect(find.byTooltip('Close tab list'), findsOneWidget);
      expect(find.text('Studio · Preview · Reviewer'), findsOneWidget);
      expect(calls, isEmpty);
      await tap(t, find.byTooltip('Review output · Tests'));
      expect(find.text('Reviewing tests'), findsOneWidget);
      await tap(t, find.byTooltip('Close reader'));
      expect(calls.single, {
        'action': 'pane.read',
        'target': 'w2:p11',
        'lines': 300,
      });
      await tap(t, find.byKey(const ValueKey('w2:p11')));
      expect(calls.last, {'action': 'pane.focus', 'target': 'w2:p11'});
      expect(selections, isEmpty);
      expect(find.byTooltip('Close tab list'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('finished agents stay listed, newest first, unseen ones marked', (
    t,
  ) async {
    // Herdr counts every status change in a session. A finished turn keeps
    // its count until the agent works again. Done means not yet viewed.
    String layout({bool resumed = false}) => jsonEncode({
      'generation': '1:2:3',
      'active': 'w1:t1',
      'tabs': [
        tab(1, 'Onboarding', ['working']),
        tab(
          2,
          'Release',
          [resumed ? 'working' : 'done'],
          finished: [resumed ? null : 40],
        ),
        tab(3, 'Docs', ['idle'], finished: [25]),
        tab(4, 'Server', ['idle']),
        tab(5, 'Search', ['done'], finished: [31]),
        tab(1, 'Preview', ['idle', 'blocked'], other: true, finished: [12]),
      ],
    });
    var resumed = false;
    await mount(t, height: 1400, load: () => layout(resumed: resumed));
    await tap(t, find.byTooltip('View agents'));
    expect(agentSections(t), {
      'Needs input': ['Tests'],
      'Working': ['Editor'],
      'Recently finished': ['Editor', 'Editor', 'Editor', 'Editor'],
      'Idle': [],
    });
    expect(order(t, ['w1:p20', 'w1:p50', 'w1:p30', 'w2:p10']), isTrue);
    expect(unread(t, 'w1:p20'), isTrue);
    expect(unread(t, 'w1:p50'), isTrue);
    expect(unread(t, 'w1:p30'), isFalse);
    expect(unread(t, 'w1:p40'), isFalse);
    // Idle agents never finished work here, so they wait behind a tap.
    expect(find.byKey(const ValueKey('w1:p40')), findsNothing);
    await tap(t, find.byKey(const ValueKey('agents:Idle')));
    expect(sectionOf(t, 'w1:p40'), 'Idle');
    final seen = t.widget<Text>(
      find
          .descendant(
            of: find.byKey(const ValueKey('w1:p30')),
            matching: find.byType(Text),
          )
          .first,
    );
    expect(seen.style?.fontWeight, FontWeight.w400);
    expect(find.text('Show all'), findsNothing);
    await tap(t, find.byTooltip('Close tab list'));
    resumed = true;
    await tap(t, find.byTooltip('View agents'));
    expect(sectionOf(t, 'w1:p20'), 'Working');
    expect(order(t, ['w1:p50', 'w1:p30', 'w2:p10']), isTrue);
    await t.enterText(find.byType(TextField), 'docs');
    await t.pumpAndSettle();
    expect(agentSections(t), {
      'Recently finished': ['Editor'],
    });
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('agents that share a name are told apart by tab and pane', (
    t,
  ) async {
    Map<String, Object> plain(int n, String label, int panes) => {
      'id': 'w1:t$n',
      'number': n,
      'workspaceId': 'w1',
      'workspace': 'Acme',
      'label': label,
      'folder': 'site',
      'agent': 'claude',
      'state': 'idle',
      'panes': [
        for (var i = 0; i < panes; i++)
          {'id': 'w1:p$n$i', 'label': 'claude', 'state': 'idle'},
      ],
      'agents': [
        for (var i = 0; i < panes; i++)
          {
            'paneId': 'w1:p$n$i',
            'name': 'claude',
            'state': 'idle',
            'changed': n * 10 + i,
            'finished': n * 10 + i,
          },
      ],
    };
    final data = jsonEncode({
      'generation': '1:2:3',
      'active': 'w1:t1',
      'tabs': [plain(1, 'api', 1), plain(2, 'web', 2)],
    });
    await mount(t, load: () => data);
    await tap(t, find.byTooltip('View agents'));
    expect(agentSections(t), {
      'Recently finished': ['web', 'web', 'api'],
    });
    expect(find.text('Acme · Pane 2 · claude'), findsOneWidget);
    expect(find.text('Acme · Pane 1 · claude'), findsOneWidget);
    expect(find.text('Acme · claude'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('long names and a workspace rename preserve the selected ID', (
    t,
  ) async {
    final feed = StreamController<String>();
    addTearDown(feed.close);
    await mount(
      t,
      width: 320,
      scale: 1.25,
      feed: feed.stream,
      act: (_, _) async => {'ok': true},
    );
    feed.add(snapshot());
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Browse Herdr tabs'));
    await tap(t, find.text('Studio'));
    const title = 'Review the newest updates to the release candidate for iOS';
    feed.add(
      snapshot()
          .replaceAll('Preview', title)
          .replaceAll('Studio', 'Mobile app launch and onboarding'),
    );
    await t.pumpAndSettle();
    expect(find.text('Mobile app launch and onboarding'), findsOneWidget);
    expect(find.text('Blocked'), findsOneWidget);
    await tap(t, find.text(title));
    expect(find.byTooltip('Close tab list'), findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'compact screen keeps status, pane controls and actions reachable',
    (t) async {
      await mount(
        t,
        width: 320,
        scale: 1.25,
        act: (_, request) async => {'ok': true},
      );
      await tap(t, find.byTooltip('Browse Herdr tabs'));
      await tap(t, find.text('Studio'));
      await tap(t, find.byTooltip('Show panes · Preview'));
      expect(find.byTooltip('Pane actions · w2:p11'), findsOneWidget);
      await tap(t, find.byTooltip('All tabs'));
      await tap(t, find.text('Agents · 2'));
      expect(sectionOf(t, 'w2:p11'), 'Needs input');
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
