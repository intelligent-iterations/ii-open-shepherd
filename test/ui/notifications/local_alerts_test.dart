import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/herdr_alerts.dart';
import 'package:ii_open_shepherd/data/ssh/shell_connection.dart';
import 'package:ii_open_shepherd/domain/endpoint.dart';
import 'package:ii_open_shepherd/domain/terminal_alert_source.dart';
import 'package:ii_open_shepherd/ui/notifications/alert_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const first = CompletionFrame('socket-a', {'w1:p1': 7}, {}, {});
  const next = CompletionFrame(
    'socket-a',
    {'w1:p1': 9},
    {},
    {'w1:p1': 'Hello 👋'},
  );
  test('reply defaults respect saved privacy choices and helper support', () {
    AlertMode mode(String? saved, {bool helper = true}) =>
        AlertMode.preview.forSession(saved, supportsReplies: helper);
    expect(mode(null), AlertMode.preview);
    expect(mode('basic'), AlertMode.basic);
    expect(mode('off'), AlertMode.off);
    expect(mode(null, helper: false), AlertMode.off);
    expect(mode('basic', helper: false), AlertMode.basic);
    expect(mode('preview', helper: false), AlertMode.off);
  });

  test(
    'a missing or blank reply stays quiet unless counters were requested',
    () {
      const empty = CompletionFrame(
        'socket-a',
        {'w1:p1': 9, 'w1:p2': 1},
        {},
        {'w1:p1': '  ', 'w1:p2': 'Another pane'},
      );
      expect(AlertMode.preview.notificationBody(next, 'w1:p1'), 'Hello 👋');
      expect(AlertMode.preview.notificationBody(first, 'w1:p1'), isNull);
      expect(AlertMode.preview.notificationBody(empty, 'w1:p1'), isNull);
      expect(
        AlertMode.preview.notificationBody(empty, 'w1:p2'),
        'Another pane',
      );
      expect(AlertMode.off.notificationBody(next, 'w1:p1'), isNull);
      expect(
        AlertMode.basic.notificationBody(next, 'w1:p1'),
        'Pane w1:p1 · Turn 9',
      );
    },
  );

  test('fresh subscriptions and new socket generations start quietly', () {
    expect(first.advancedSince(null), isEmpty);
    const replacement = CompletionFrame('socket-b', {'w1:p1': 20}, {}, {});
    expect(replacement.advancedSince(first), isEmpty);
  });

  test(
    'reconnect catches up once per changed pane and saves no message text',
    () {
      final old = CompletionFrame.decode(first.cursor);
      expect(next.advancedSince(old), ['w1:p1']);
      expect(next.cursor, isNot(contains('Hello')));
      expect(next.advancedSince(CompletionFrame.decode(next.cursor)), isEmpty);
    },
  );

  test('SSH chunks can split inside UTF-8 and across frames', () async {
    final encoded = utf8.encode(
      '${first.cursor}\n${jsonEncode({'generation': next.generation, 'panes': next.panes, 'keys': {}, 'messages': next.messages})}\n',
    );
    final frames = await HerdrAlerts.frames(
      Stream.fromIterable(encoded.map((byte) => [byte])),
    ).toList();
    expect(frames.first.cursor, first.cursor);
    expect(frames.last.messages, next.messages);
  });

  test(
    'plugin data is bounded, typed and distinct from terminal output',
    () async {
      for (final data in [
        'bad frame\n',
        '{"generation":"a","panes":{"bad pane":99},"keys":{}}\n',
        (first.cursor),
        'x' * (601 * 1024),
      ]) {
        await expectLater(
          HerdrAlerts.frames(Stream.value(utf8.encode(data))).drain<void>(),
          throwsFormatException,
        );
      }
    },
  );

  testWidgets('a pending choice cannot enable alerts on another session', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final connection = ShellConnection()..supportsHerdr = true;
    final key = GlobalKey();
    final name = ValueNotifier('first');
    addTearDown(name.dispose);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: name,
            builder: (_, session, _) => AlertButton(
              key: key,
              prefs: prefs,
              source: HerdrAlerts(
                connection,
                'terminal',
                session,
                const Endpoint('localhost', 22, 'alice'),
                'pinned',
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.byTooltip('Local alerts'));
    await t.pumpAndSettle();
    name.value = 'second';
    await t.pumpAndSettle();
    await t.tap(find.text('Include reply previews'));
    await t.pumpAndSettle();
    expect(prefs.getKeys(), isEmpty);
    await t.tap(find.byTooltip('Local alerts'));
    await t.pumpAndSettle();
    expect(find.text('Herdr · second alerts'), findsOneWidget);
    await t.tap(find.text('Off'));
    await t.pumpAndSettle();
    expect(prefs.getKeys().single, contains('second'));
  });

  test('plugin identities isolate accounts, ports, host keys and sessions', () {
    String scope(Endpoint endpoint, String pin, String session) => HerdrAlerts(
      ShellConnection(),
      'terminal',
      session,
      endpoint,
      pin,
    ).identity;
    const one = Endpoint('localhost', 22, 'alice');
    expect({
      scope(one, 'first', 'default'),
      scope(one, 'first', 'other'),
      scope(one, 'second', 'default'),
      scope(const Endpoint('localhost', 2222, 'alice'), 'first', 'default'),
      scope(const Endpoint('localhost', 22, 'bob'), 'first', 'default'),
    }, hasLength(5));
  });
}
