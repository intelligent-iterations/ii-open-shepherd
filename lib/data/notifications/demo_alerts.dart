import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../domain/demo_session.dart';

/// Route demo taps before any attempt to resolve a saved SSH login.
abstract final class DemoLinks {
  static final pending = ValueNotifier<DemoTarget?>(null);

  static bool receive(String? payload) {
    if (payload == null || !payload.startsWith('demo.')) return false;
    final target = DemoTarget.parse(payload);
    if (target != null) pending.value = target;
    return true;
  }
}

class DemoAlerts {
  static const firstId = 0x7fff0000;
  final _plugin = FlutterLocalNotificationsPlugin();
  final _timers = <int, Timer>{};
  bool _closed = false;

  // Serialize cancel and schedule across route transitions, including fast
  // close/reopen while a platform channel call is still in flight.
  static Future<void> _queue = Future.value();

  Future<bool> schedule(DemoTarget target, DateTime due) {
    final result = _queue.then((_) => _schedule(target, due));
    _queue = result.then((_) {});
    return result;
  }

  static int idFor(DemoAgent agent) => firstId + agent.index;

  Future<bool> _schedule(DemoTarget target, DateTime due) async {
    if (_closed) return false;
    final id = idFor(target.agent);
    final title = 'Demo · ${target.agent.name} · ${target.agent.tab}';
    final body = target.reply.text;
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        'demo_replies',
        'Demo replies',
        importance: Importance.high,
        priority: Priority.high,
        styleInformation: BigTextStyleInformation(body),
      ),
      iOS: const DarwinNotificationDetails(
        presentBanner: true,
        presentList: true,
      ),
    );
    _timers.remove(id)?.cancel();
    try {
      await _plugin.cancel(id: id);
      if (_closed) return false;
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        payload: target.payload,
        scheduledDate: tz.TZDateTime.from(due, tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: details,
      );
      // Android can batch inexact alarms. While our process is awake,
      // deliver promptly if the system still has the alarm queued.
      if (Platform.isAndroid && !_closed) {
        _timers[id] = Timer(due.difference(DateTime.now()), () {
          _queue = _queue.then((_) async {
            try {
              final pending = await _plugin.pendingNotificationRequests();
              if (_closed ||
                  !pending.any(
                    (n) => n.id == id && n.payload == target.payload,
                  )) {
                return;
              }
              await _plugin.cancel(id: id);
              if (!_closed) {
                await _plugin.show(
                  id: id,
                  title: title,
                  body: body,
                  payload: target.payload,
                  notificationDetails: details,
                );
              }
            } on Object {
              // A system notification failure never interrupts the demo.
            }
          });
        });
      }
      return !_closed;
    } on Object {
      return false;
    }
  }

  void close() {
    _closed = true;
    for (final timer in _timers.values) {
      timer.cancel();
    }
    if (!Platform.isAndroid && !Platform.isIOS) return;
    _queue = _queue.then((_) async {
      for (final agent in DemoAgent.values) {
        try {
          await _plugin.cancel(id: idFor(agent));
        } on Object {
          // Keep clearing other demo alerts even if one is unavailable.
        }
      }
    });
  }
}
