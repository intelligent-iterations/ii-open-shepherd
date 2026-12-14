import 'dart:async';

import 'package:flutter/services.dart';

/// A single, user-started iOS task. It never opens another SSH connection.
/// Only successful checks count toward progress. The native side also has
/// a hard deadline in case the Dart isolate or transport stops responding.
class CompletionWatch {
  CompletionWatch(this.onChange);
  static const _channel = MethodChannel('relay/completionWatch');
  static int _serial = 0;
  static const checks = 90;
  static const duration = Duration(minutes: 15);
  final void Function() onChange;
  int completed = 0;
  int? _id;
  Timer? _deadline;
  bool get active => _id != null;

  static Future<bool> _call(String method, [Map<String, int>? data]) async {
    try {
      return await _channel.invokeMethod<bool>(method, data) == true;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  static Future<bool> available() => _call('available');

  Future<bool> begin() async {
    if (active) return false;
    final id = ++_serial;
    _id = id;
    completed = 0;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'expired' && call.arguments == _id) {
        _clear();
        onChange();
      }
    });
    final granted = await _call('begin', {'id': id, 'checks': checks});
    if (_id != id) return false;
    if (!granted) {
      _clear();
      return false;
    }
    _deadline = Timer(duration, () => stop());
    onChange();
    return true;
  }

  void checked({required bool delivered}) {
    final id = _id;
    if (id == null || _deadline == null) return;
    completed++;
    if (delivered || completed == checks) {
      stop(success: true);
      return;
    }
    unawaited(_report(id, completed));
  }

  Future<void> _report(int id, int count) async {
    final ok = await _call('checked', {'id': id, 'checks': count});
    if (!ok && _id == id) stop();
  }

  void _clear() {
    _deadline?.cancel();
    _deadline = null;
    _id = null;
    _channel.setMethodCallHandler(null);
  }

  void stop({bool success = false, bool notify = true}) {
    final id = _id;
    if (id == null) return;
    _clear();
    unawaited(_call('finish', {'id': id, 'success': success ? 1 : 0}));
    if (notify) onChange();
  }
}
