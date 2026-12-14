import 'dart:convert';

/// The server owns sessions. Never interpolate directories, sockets or display
/// labels returned by a remote command into a new SSH command.
abstract final class SessionCatalog {
  static final _name = RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,63}$');
  static bool valid(String value) =>
      _name.hasMatch(value) && !value.startsWith('-');

  static List<String> running(List<int> bytes) {
    if (bytes.length > 262144) throw const FormatException();
    final data = jsonDecode(utf8.decode(bytes));
    if (data is! Map || data['sessions'] is! List) {
      throw const FormatException();
    }
    final names = <String>{};
    for (final row in data['sessions']) {
      if (row case {'name': String name, 'running': true}) {
        if (valid(name)) names.add(name);
      }
    }
    return names.toList()..sort();
  }

  static const _lookup = r'''
if command -v herdr >/dev/null 2>&1; then bin=herdr
elif [ -x "$HOME/.local/bin/herdr" ]; then bin="$HOME/.local/bin/herdr"
elif [ -x /opt/homebrew/bin/herdr ]; then bin=/opt/homebrew/bin/herdr
elif [ -x /usr/local/bin/herdr ]; then bin=/usr/local/bin/herdr
else printf "%s\n" "Herdr is unavailable. Use Open SSH shell to check your PATH."; exit 127
fi
''';
  static String _script(String command) =>
      "exec /bin/sh -c '${_lookup + command}'";
  static String get list => _script(r'exec "$bin" session list --json');
  static String launch(String name) {
    if (!valid(name)) throw const FormatException('Invalid session name.');
    if (name == 'default') return _script(r'exec "$bin"');
    return _script('exec "\$bin" session attach "$name"');
  }
}
