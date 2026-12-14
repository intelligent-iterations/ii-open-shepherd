import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';
import 'package:ii_open_shepherd/ui/terminal/terminal_viewport.dart';

Map<String, Object> row({bool zoomed = false, int active = 1}) => {
  'id': 'w1:t1',
  'workspaceId': 'w1',
  'workspace': 'Studio',
  'label': 'Tasks',
  'folder': 'work',
  'agent': '',
  'number': 1,
  'state': 'unknown',
  'zoomed': zoomed,
  'columns': 2,
  'panes': [
    for (final n in [1, 2])
      {
        'id': 'w1:p$n',
        'label': 'View $n',
        'active': active == n,
        'center': n == 1 ? .25 : .75,
      },
  ],
};

void main() {
  testWidgets(
    'split PTY pans, follows focus and returns to one screen on zoom',
    (t) async {
      const child = ColoredBox(key: ValueKey('pty'), color: Colors.black);
      Future<void> pump({bool zoomed = false, int active = 1}) async {
        await t.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 390,
                height: 550,
                child: TerminalViewport(
                  tab: HerdrTab(row(zoomed: zoomed, active: active)),
                  child: child,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      await pump();
      final target = find.byKey(const ValueKey('pty'));
      final parent = find.byType(TerminalViewport);
      final left = t.getRect(parent).left;
      expect(t.getSize(target).width, 780);
      await t.drag(parent, const Offset(-260, 0));
      await t.pumpAndSettle();
      expect(t.getRect(target).left, lessThan(left - 150));
      await pump(active: 2);
      expect(t.getRect(target).right, closeTo(left + 390, 1));
      await pump(zoomed: true);
      expect(t.getRect(target).width, 390);
      expect(t.getRect(target).left, closeTo(left, 1));
    },
  );

  testWidgets('stacked or unknown layouts stay phone width on focus changes', (
    t,
  ) async {
    const key = ValueKey('stacked');
    for (final columns in [1, null]) {
      for (final active in [1, 2]) {
        final data = row(active: active);
        if (columns == null) {
          data.remove('columns');
        } else {
          data['columns'] = columns;
        }
        await t.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: 390,
                height: 540,
                child: TerminalViewport(
                  tab: HerdrTab(data),
                  child: const SizedBox(key: key),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final scroll = t
            .widget<SingleChildScrollView>(
              find.byKey(const ValueKey('terminal-horizontal')),
            )
            .controller!;
        await t.drag(find.byType(TerminalViewport), const Offset(-210, 0));
        await t.pumpAndSettle();
        expect(scroll.position.maxScrollExtent, 0);
        expect(scroll.offset, 0);
        expect(t.getSize(find.byKey(key)).width, 390);
      }
    }
  });

  testWidgets(
    'reader filters locally and close cancellation sends no command',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(375, 750);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final calls = <Map<String, Object>>[];
      final snapshot = jsonEncode({
        'active': 'w1:t1',
        'generation': '1:2:3',
        'tabs': [row()],
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: AppBar(
              title: HerdrNavigation(
                load: (_) async => snapshot,
                act: (generation, args) async {
                  expect(generation, '1:2:3');
                  calls.add(args);
                  return {'text': 'first line\nsecond line\n'};
                },
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.byTooltip('Browse Herdr tabs'));
      await tap(find.text('Review output'));
      expect(find.text('first line'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'second');
      await t.pumpAndSettle();
      expect(find.text('first line'), findsNothing);
      expect(find.text('second line'), findsOneWidget);
      expect(calls.single, {
        'action': 'pane.read',
        'target': 'w1:p1',
        'lines': 300,
      });
      await tap(find.byTooltip('Close reader'));
      await tap(find.widgetWithText(ListTile, 'Studio'));
      await tap(find.byTooltip('Tab actions · Tasks'));
      await tap(find.text('Close tab'));
      expect(find.textContaining('closes 2 panes'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(calls.length, 1);
      await tap(find.byTooltip('Close tab list'));
      await t.pumpWidget(const SizedBox.shrink());
      expect(t.takeException(), isNull);
    },
  );
}
