import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/herdr_alerts.dart';
import 'package:ii_open_shepherd/data/notifications/notification_links.dart';
import 'package:ii_open_shepherd/data/ssh/shell_connection.dart';
import 'package:ii_open_shepherd/domain/endpoint.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const ep = Endpoint('server.example', 2200, 'alice');
  const gen = '1:2:300';
  late SharedPreferences prefs;
  late String source;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      ep.pluginKey: true,
      ep.pinKey: 'verified',
      'host': 'other.example',
    });
    prefs = await SharedPreferences.getInstance();
    source = HerdrAlerts(
      ShellConnection(),
      'terminal',
      'builds',
      ep,
      'verified',
    ).identity;
  });
  tearDown(() => NotificationLinks.pending.value = null);

  test('opaque payload resolves only the trusted account and pane', () async {
    final id = await NotificationLinks.save(prefs, source, gen, 'w5:p17');
    expect(id, matches(r'^[A-Za-z0-9_-]{24}$'));
    final target = NotificationLinks.resolve(prefs, id)!;
    expect(target.matches(ep, prefs), isTrue);
    expect(
      target.matches(const Endpoint('server.example', 2200, 'bob'), prefs),
      isFalse,
    );
    expect(
      target.matches(const Endpoint('server.example', 22, 'alice'), prefs),
      isFalse,
    );
    expect(target.pane, 'w5:p17');
    expect(target.generation, gen);
    expect(target.session, 'builds');
    await prefs.setBool(ep.pluginKey, false);
    expect(NotificationLinks.resolve(prefs, id), isNull);
    await prefs.setBool(ep.pluginKey, true);
    await prefs.setString(ep.pinKey, 'changed');
    expect(NotificationLinks.resolve(prefs, id), isNull);
  });

  test('expired and malformed links cannot supply a command', () async {
    final first = await NotificationLinks.save(prefs, source, gen, 'w2:p2');
    for (var i = 0; i < 64; i++) {
      await NotificationLinks.save(prefs, source, gen, 'w2:p$i');
    }
    expect(NotificationLinks.resolve(prefs, first), isNull);
    for (final id in [
      null,
      'herdr --session builds',
      'aaaaaaaaaaaaaaaaaaaaaaaa',
      await NotificationLinks.save(prefs, source, gen, 'w2:p1 && echo ignored'),
      await NotificationLinks.save(prefs, source, '1:2:3 extra', 'w1:p1'),
      await NotificationLinks.save(prefs, '[]', gen, 'w1:p1'),
    ]) {
      expect(NotificationLinks.resolve(prefs, id), isNull);
    }
  });

  testWidgets('cold notification selects the right login without signing in', (
    t,
  ) async {
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
    );
    final id = await NotificationLinks.save(prefs, source, gen, 'w2:p1');
    NotificationLinks.open(prefs, id);
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    expect(find.text('Sign in to open Herdr · builds'), findsOneWidget);
    expect(find.text('server.example:2200'), findsOneWidget);
    expect(find.text('alice'), findsOneWidget);
    expect(
      t.widget<TextFormField>(find.byType(TextFormField).last).controller!.text,
      isEmpty,
    );
    await t.tap(find.byTooltip('Dismiss notification link'));
    await t.pumpAndSettle();
    expect(NotificationLinks.pending.value, isNull);
  });
}
