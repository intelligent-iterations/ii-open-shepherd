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
  double width = 375,
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 760);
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
              return snapshot(active: target);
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
      expect(find.text('Reviewer · Tests'), findsOneWidget);
      expect(find.text('Idle'), findsNothing);
      feed.add(snapshot(state: 'done'));
      await t.pumpAndSettle();
      expect(find.text('Reviewer · Tests'), findsNothing);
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
      await tap(t, find.byTooltip('View active agents'));
      expect(find.text('Active agents'), findsOneWidget);
      expect(find.text('Studio · Preview · Pane 2'), findsOneWidget);
      expect(find.text('Idle'), findsNothing);
      expect(calls, isEmpty);
      await tap(t, find.byTooltip('Review output · Tests'));
      expect(find.text('Reviewing tests'), findsOneWidget);
      await tap(t, find.byTooltip('Close reader'));
      expect(calls.single, {
        'action': 'pane.read',
        'target': 'w2:p11',
        'lines': 300,
      });
      await tap(t, find.text('Reviewer · Tests'));
      expect(calls.last, {'action': 'pane.focus', 'target': 'w2:p11'});
      expect(selections, isEmpty);
      expect(find.text('Active agents'), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('a quiet session still lets you find completed agents', (
    t,
  ) async {
    final feed = StreamController<String>();
    addTearDown(feed.close);
    await mount(t, feed: feed.stream);
    feed.add(snapshot());
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('View active agents'));
    feed.add(snapshot(studio: false).replaceAll('working', 'idle'));
    await t.pumpAndSettle();
    expect(find.text('No active agents'), findsOneWidget);
    expect(find.text('1 Done'), findsOneWidget);
    await tap(t, find.text('Show all'));
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Idle'), findsOneWidget);
    await tap(t, find.text('Active only'));
    expect(find.text('No active agents'), findsOneWidget);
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
      expect(find.text('Blocked'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
