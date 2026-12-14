import 'package:flutter/services.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import '../../domain/endpoint.dart';
import '../ssh/connection_failure.dart';

const _channel = MethodChannel('relay/deviceStorage');

/// The app keeps the synchronous preferences cache for existing SSH and
/// notification code. Its persistence backend is the encrypted device vault.
class DevicePreferences extends SharedPreferencesStorePlatform {
  static void install() {
    SharedPreferencesStorePlatform.instance = DevicePreferences();
  }

  @override
  Future<Map<String, Object>> getAll() async {
    final settings = await _channel.invokeMapMethod<String, Object>('settings');
    if (settings == null) throw StateError('Settings unavailable');
    return settings;
  }

  Future<bool> _write(String action, [Map<String, Object>? args]) async {
    try {
      return await _channel.invokeMethod<bool>(action, args) == true;
    } on PlatformException {
      // File protection can prevent writes after iOS locks the device.
      return false;
    }
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) =>
      _write('change', {'key': key, 'value': value});

  @override
  Future<bool> remove(String key) => _write('change', {'key': key});

  @override
  Future<bool> clear() => _write('clearSettings');
}

/// Only the selected login's credentials are read. They never populate the
/// editable form, so pasting a new hostname cannot redirect a saved password.
class SavedLogin {
  const SavedLogin(this.endpoint, this.pin, this.usesKey);

  final Endpoint endpoint;
  final String pin;
  final bool usesKey;

  String get label => '${endpoint.user}@${endpoint.address}';

  Map<String, Object> get _identity => {
    'host': endpoint.host,
    'port': endpoint.port,
    'user': endpoint.user,
    'pin': pin,
    'usesKey': usesKey,
  };

  factory SavedLogin._parse(Map<Object?, Object?> row) {
    final ep = Endpoint(
      row['host'] as String,
      row['port'] as int,
      row['user'] as String,
    );
    final pin = row['pin'] as String;
    if (ep.host.isEmpty ||
        ep.user.isEmpty ||
        ep.port < 1 ||
        ep.port > 65535 ||
        pin.isEmpty) {
      throw const FormatException();
    }
    return SavedLogin(ep, pin, row['usesKey'] as bool);
  }

  static Future<List<SavedLogin>> list() async {
    final items = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'list',
    );
    if (items == null) throw StateError('Saved logins unavailable');
    return items.map(SavedLogin._parse).toList();
  }

  Future<void> save(String secret, String? keyText) async {
    if ((keyText != null) != usesKey || pin.isEmpty) {
      throw const FormatException();
    }
    await _require('save', {
      ..._identity,
      'secret': secret,
      'keyText': ?keyText,
    });
  }

  Future<void> forget() => _require('forget', _identity);

  Future<void> _require(String method, Map<String, Object> args) async {
    if (await _channel.invokeMethod<bool>(method, args) != true) {
      throw StateError('Could not update local storage');
    }
  }

  bool matches(Endpoint target, String? fingerprint) =>
      endpoint.pluginKey == target.pluginKey && pin == fingerprint;

  Future<({String secret, String? keyText})> unlock(String? trustedPin) async {
    if (trustedPin != pin) {
      throw const ConnectionFailure('Saved host key no longer matches.');
    }
    final row = await _channel.invokeMapMethod<String, Object>(
      'unlock',
      _identity,
    );
    if (row == null) throw const FormatException();
    final stored = SavedLogin._parse(row);
    final key = row['keyText'] as String?;
    final secret = row['secret'] as String;
    if (!matches(stored.endpoint, stored.pin) ||
        usesKey != stored.usesKey ||
        usesKey != (key != null) ||
        (key == null ? secret.isEmpty : key.isEmpty)) {
      throw const FormatException();
    }
    return (secret: secret, keyText: key);
  }
}
