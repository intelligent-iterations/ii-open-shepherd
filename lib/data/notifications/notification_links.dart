import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/endpoint.dart';
import '../ssh/shell_connection.dart';

/// Only an opaque lookup key leaves the app's preferences. A notification
/// cannot supply an SSH command, credential, server address or session name.
class NotificationLinks {
  static const _index = 'notificationLinks.v1';
  static final pending = ValueNotifier<HerdrTarget?>(null);

  static Future<String?> save(
    SharedPreferences store,
    String source,
    String generation,
    String pane,
  ) async {
    final rng = Random.secure();
    final id = base64Url.encode(List.generate(18, (_) => rng.nextInt(256)));
    final item = jsonEncode([source, generation, pane]);
    final entries = store.getStringList(_index) ?? [];
    final saved = await store.setStringList(_index, [
      '$id.$item',
      ...entries.take(63),
    ]);
    return saved ? id : null;
  }

  static HerdrTarget? resolve(SharedPreferences store, String? id) {
    if (id == null || !RegExp(r'^[a-zA-Z0-9_-]{24}$').hasMatch(id)) return null;
    try {
      final entries = store.getStringList(_index) ?? [];
      final item = entries.firstWhere((e) => e.startsWith('$id.'));
      final [String source, String generation, String pane] =
          jsonDecode(item.substring(id.length + 1)) as List;
      final [String kind, String plugin, String pin, String session] =
          jsonDecode(source) as List;
      if (kind != 'herdr' || !plugin.startsWith('plugin.herdr.')) return null;
      final [String host, int port, String user] =
          jsonDecode(plugin.substring('plugin.herdr.'.length)) as List;
      final endpoint = Endpoint(host, port, user);
      if (endpoint.pluginKey != plugin ||
          store.getBool(plugin) != true ||
          store.getString(endpoint.pinKey) != pin ||
          !RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,63}$').hasMatch(session) ||
          !ShellConnection.validGeneration.hasMatch(generation) ||
          !RegExp(r'^w[0-9a-zA-Z]+:p[0-9a-zA-Z]+$').hasMatch(pane) ||
          pane.length > 64) {
        return null;
      }
      return HerdrTarget(endpoint, pin, session, generation, pane);
    } on Object {
      // Corrupt metadata or a target evicted by newer notifications.
      return null;
    }
  }

  static void open(SharedPreferences store, String? id) {
    pending.value = resolve(store, id);
  }

  static void clear(HerdrTarget target) {
    if (identical(pending.value, target)) pending.value = null;
  }
}

class HerdrTarget {
  const HerdrTarget(
    this.endpoint,
    this.pin,
    this.session,
    this.generation,
    this.pane,
  );
  final Endpoint endpoint;
  final String pin, session, generation, pane;

  bool matches(Endpoint current, SharedPreferences store) =>
      current.pluginKey == endpoint.pluginKey &&
      store.getString(current.pinKey) == pin &&
      store.getBool(current.pluginKey) == true;
}
