import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/session_heartbeat.dart';

void main() {
  testWidgets(
    'received shell output keeps a session with a delayed ping alive',
    (t) async {
      final delayed = Completer<void>();
      var probes = 0, losses = 0;
      final monitor = SessionHeartbeat(
        ping: () {
          probes++;
          return delayed.future;
        },
        onLost: () => losses++,
      );
      monitor.resume();
      for (var i = 0; i < 5; i++) {
        monitor.receivedData();
        await t.pump(const Duration(seconds: 25));
      }
      expect(losses, 0);
      expect(probes, 1);
      delayed.complete();
      await t.pump();
      monitor.pause();
    },
  );

  testWidgets(
    'an unresponsive connection is replaced promptly after a long suspension',
    (t) async {
      final delayed = Completer<void>();
      var losses = 0;
      final monitor = SessionHeartbeat(
        ping: () => delayed.future,
        onLost: () => losses++,
      );
      monitor.resume();
      monitor.pause();
      await t.pump(const Duration(minutes: 11));
      expect(losses, 0);
      monitor.resume(afterLongPause: true);
      await t.pump(const Duration(seconds: 10));
      monitor.recheck();
      expect(losses, 0);
      await t.pump(const Duration(seconds: 5));
      expect(losses, 1);
      delayed.complete();
      await t.pump();
      await t.pump(const Duration(minutes: 1));
      expect(losses, 1);
    },
  );

  testWidgets(
    'traffic on the existing socket extends a network-change deadline',
    (t) async {
      final delayed = Completer<void>();
      var losses = 0;
      final monitor = SessionHeartbeat(
        ping: () => delayed.future,
        onLost: () => losses++,
      );
      monitor.resume();
      monitor.recheck();
      await t.pump(const Duration(seconds: 12));
      monitor.receivedData();
      await t.pump(const Duration(seconds: 6));
      expect(losses, 0);
      monitor.recheck();
      monitor.pause();
      await t.pump(const Duration(seconds: 30));
      expect(losses, 0);
      delayed.complete();
      await t.pump();
    },
  );

  testWidgets('a pre-suspension pong cannot acknowledge a new route', (
    t,
  ) async {
    final before = Completer<void>(), after = Completer<void>();
    var probes = 0, losses = 0;
    final monitor = SessionHeartbeat(
      ping: () => probes++ == 0 ? before.future : after.future,
      onLost: () => losses++,
    );
    monitor.resume();
    monitor.pause();
    await t.pump(const Duration(minutes: 10));
    monitor.resume(afterLongPause: true);
    expect(probes, 2);
    before.complete();
    await t.pump();
    await t.pump(const Duration(seconds: 15));
    expect(losses, 1);
    after.complete();
    await t.pump();
  });
  testWidgets('background time does not count towards the outage deadline', (
    t,
  ) async {
    final unanswered = Completer<void>();
    var losses = 0;
    final monitor = SessionHeartbeat(
      ping: () => unanswered.future,
      onLost: () => losses++,
    );
    monitor.resume();
    await t.pump(const Duration(seconds: 50));
    monitor.pause();
    await t.pump(const Duration(minutes: 10));
    monitor.resume();
    await t.pump(const Duration(seconds: 74));
    expect(losses, 0);
    await t.pump(const Duration(seconds: 1));
    expect(losses, 1);
    await t.pump(const Duration(minutes: 2));
    expect(losses, 1);
    unanswered.complete();
    await t.pump();
  });
}
