import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';

Finder section(String title, int count) => find.descendant(
  of: find.byKey(ValueKey('agents:$title')),
  matching: find.text('$count'),
);

void main() {
  testWidgets(
    'live counts and split agents update without closing the picker',
    (t) async {
      final feed = StreamController<String>();
      addTearDown(feed.close);
      String snapshot(String state) => jsonEncode({
        'active': 'w1:t1',
        'tabs': [
          {
            'id': 'w1:t1',
            'workspaceId': 'w1',
            'workspace': 'Work',
            'label': 'Editor',
            'folder': 'repo',
            'agent': 'Builder',
            'number': 1,
            'state': state,
            'agents': [
              {'name': 'Builder', 'state': state},
              {'name': 'Review', 'state': 'idle'},
            ],
          },
        ],
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: HerdrNavigation(
                load: (_) async => snapshot('working'),
                statuses: () => feed.stream,
              ),
            ),
          ),
        ),
      );
      feed.add(snapshot('working'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('View agents'));
      await t.pumpAndSettle();
      expect(section('Working', 1), findsOneWidget);
      expect(section('Idle', 1), findsOneWidget);
      expect(find.text('Work · Review'), findsNothing);
      expect(find.text('Show all'), findsNothing);
      await t.tap(find.byKey(const ValueKey('agents:Idle')));
      await t.pumpAndSettle();
      expect(find.text('Work · Review'), findsOneWidget);
      feed.add(snapshot('blocked'));
      await t.pumpAndSettle();
      expect(find.text('Work · Builder'), findsOneWidget);
      expect(section('Needs input', 1), findsOneWidget);
      expect(find.byKey(const ValueKey('agents:Working')), findsNothing);
      expect(section('Idle', 1), findsOneWidget);
      expect(find.text('Work · Review'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('tab picker stays in Flutter and allows a retry if SSH fails', (
    t,
  ) async {
    final reply = Completer<String>();
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(
            title: HerdrNavigation(
              load: (_) {
                calls++;
                return reply.future;
              },
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Browse Herdr tabs'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 450));
    expect(find.text('Loading Herdr tabs\u2026'), findsOneWidget);
    reply.completeError(StateError('host helper unavailable'));
    await t.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Use terminal switcher'), findsNothing);
    final before = calls;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(calls, greaterThan(before));
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    await t.pumpWidget(const SizedBox());
  });

  testWidgets(
    'workspace search and tab switching use the server\u2019s selected tab',
    (t) async {
      var active = 't7';
      final requests = <String>[];
      Future<String> load(String? target) async {
        if (target != null) {
          requests.add(target);
          active = target;
        }
        return jsonEncode({
          'active': active,
          'tabs': [
            for (var i = 0; i < 9; i++)
              {
                'id': 't$i',
                'number': i + 1,
                'workspaceId': i < 6 ? 'w1' : 'w2',
                'workspace': i < 6 ? 'Editor' : 'Builds',
                'label': 'Task $i',
                'folder': 'repo',
                'agent': 'Codex',
                'state': i == 7 ? 'working' : 'idle',
              },
          ],
        });
      }

      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: HerdrNavigation(load: load)),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Builds · Working · Codex'), findsOneWidget);
      await t.tap(find.byTooltip('Next Herdr tab'));
      await t.pumpAndSettle();
      expect(requests, ['t8']);
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await t.pumpAndSettle();
      expect(t.widget<ListTile>(find.byType(ListTile).first).selected, isTrue);
      await t.enterText(find.byType(TextField), 'Task 2');
      await t.pumpAndSettle();
      expect(find.byType(ListTile), findsOneWidget);
      await t.tap(find.widgetWithText(ListTile, 'Editor'));
      await t.pumpAndSettle();
      expect(requests, ['t8']);
      expect(find.byType(ListTile), findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Task 7'), findsNothing);
      await t.tap(find.widgetWithText(ListTile, 'Task 2'));
      await t.pumpAndSettle();
      expect(find.text('Editor · Idle · Codex'), findsOneWidget);
      expect(requests, ['t8', 't2']);
      await t.pumpWidget(const SizedBox());
    },
  );
}
