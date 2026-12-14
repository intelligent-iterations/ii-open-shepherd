part of 'shell_connection.dart';

/// SSH command channels and the login PTY share an sshd session process.
/// Reject an ambiguous login. Never pick a session by scanning sockets or
/// trusting a title, prompt, command typed by the user or escape sequence.
const _foreground = r'''
set -eu
set -f
export LC_ALL=C
case "$(uname -s)" in
  Darwin) comm=ucomm; statfmt=bsd ;;
  Linux) comm=comm; statfmt=gnu ;;
  *) exit 1 ;;
esac
set -- $(/bin/ps -ax -o pid=,ppid=,tty= | awk -v parent="$PPID" '$2==parent && $3 !~ /^\?/ {print $1,$3}')
[ "$#" = 2 ] || exit 1
owner=$1
tty=$2
session=$(/bin/ps -t "$tty" -o pgid=,tpgid=,$comm=,args= | awk '
  $1==$2 && $3=="herdr" {
    if (NF==4) print "default"
    if (NF==6 && $5=="--session") print $6
    if (NF==7 && $5=="session" && $6=="attach") print $7
  }')
case "$session" in ""|.*|*[!a-zA-Z0-9_.-]*) exit 1 ;; esac
[ "${#session}" -le 64 ] || exit 1
dir="$HOME/.config/herdr"
if [ "$session" != default ]; then dir="$dir/sessions/$session"; fi
socket="$dir/herdr.sock"
[ -S "$socket" ] || exit 1
stamp() {
  if [ "$statfmt" = bsd ]; then stat -f '%d:%i:%c' "$socket"
  else stat -c '%d:%i:%Z' "$socket"; fi
}
version=$(stamp)
printf '%s %s %s %s\n' "$session" "$version" "$owner" "$tty"
''';

const _cli = r'''
export HERDR_SOCKET_PATH="$socket"
if command -v herdr >/dev/null; then bin=herdr
elif [ -x "$HOME/.local/bin/herdr" ]; then bin="$HOME/.local/bin/herdr"
elif [ -x /opt/homebrew/bin/herdr ]; then bin=/opt/homebrew/bin/herdr
else bin=/usr/local/bin/herdr; fi
''';

class _Foreground {
  const _Foreground(
    this.session,
    this.stamp,
    this.owner,
    this.tty,
    this.result,
  );
  final String session, stamp, owner, tty;
  final Map<String, dynamic> result;

  factory _Foreground.parse(String output) {
    final lines = output.trim().split('\n');
    final parts = lines.first.split(' ');
    if (parts.length != 4 ||
        !ShellConnection._sessionName.hasMatch(parts[0]) ||
        !ShellConnection.validGeneration.hasMatch(parts[1]) ||
        !RegExp(r'^[0-9]{1,12}$').hasMatch(parts[2]) ||
        !RegExp(r'^(?:tty[a-zA-Z0-9]+|pts/[0-9]+)$').hasMatch(parts[3])) {
      throw const FormatException('Invalid SSH terminal');
    }
    final result = lines.length == 1
        ? <String, dynamic>{}
        : (jsonDecode(lines.skip(1).join('\n')) as Map)['result']
              as Map<String, dynamic>;
    return _Foreground(parts[0], parts[1], parts[2], parts[3], result);
  }
}

extension _HerdrDirect on ShellConnection {
  Future<_Foreground> _probe({
    String? session,
    String? command,
    String? stamp,
  }) async {
    if (session != null && !ShellConnection._sessionName.hasMatch(session) ||
        stamp != null && !ShellConnection.validGeneration.hasMatch(stamp)) {
      throw const FormatException();
    }
    final script = [
      _foreground,
      if (session != null) '[ "\$session" = "$session" ] || exit 1',
      if (stamp != null) '[ "\$version" = "$stamp" ] || exit 1',
      if (command != null) ...[_cli, command, r'[ "$(stamp)" = "$version" ]'],
    ].join('\n');
    // A quoted script keeps the login shell from expanding the POSIX code.
    final quoted = script.replaceAll("'", r"'\''");
    final client = _client!;
    final reply = await client
        .runWithResult("exec /bin/sh -c '$quoted'", stderr: false)
        .timeout(const Duration(seconds: 8));
    if (_closed || reply.exitCode != 0 || reply.stdout.length > 2000000) {
      throw const ConnectionFailure('Herdr is not in the foreground.');
    }
    return _Foreground.parse(utf8.decode(reply.stdout));
  }

  Future<String> _focusDirect(
    String session,
    String generation,
    String pane,
  ) async {
    if (_directStamp != generation) {
      throw const ConnectionFailure('Session changed.');
    }
    final input = jsonEncode({
      'id': 'focus',
      'method': 'pane.focus',
      'params': {'pane_id': pane},
    });
    final reply = await _probe(
      session: session,
      stamp: generation,
      command:
          """printf '%s\\n' '$input' | nc -w 3 -U "\$socket" | head -n 1""",
    );
    final target = reply.result['pane'];
    if (target?['pane_id'] != pane || target['focused'] != true) {
      throw const ConnectionFailure('This Herdr pane is no longer available.');
    }
    return target['tab_id'] as String;
  }

  Future<String> _directTabs(String session, String? target) async {
    final result = await _probe(
      session: session,
      stamp: _directStamp,
      command: [
        if (target != null) '"\$bin" tab focus $target >/dev/null',
        r'"$bin" api snapshot',
      ].join('\n'),
    );
    return directTabs(result.result['snapshot'] as Map, result.stamp);
  }
}

/// Minimal Flutter navigation when the server has Herdr but no Python helper.
/// Only display metadata leaves this parser. Never send terminal commands.
String directTabs(Map snapshot, String generation) {
  final groups = {for (final w in snapshot['workspaces']) w['workspace_id']: w};
  final layouts = {for (final l in snapshot['layouts']) l['tab_id']: l};
  final panes = <String, List<Map>>{};
  final folders = <String, String>{};
  for (final p in snapshot['panes']) {
    final id = p['tab_id'] as String;
    if (p['pane_id'] == layouts[id]?['focused_pane_id']) {
      final path = p['foreground_cwd'] ?? p['cwd'] ?? '';
      folders[id] =
          (path as String).split('/').where((s) => s.isNotEmpty).lastOrNull ??
          '';
    }
    final name = p['display_agent'] ?? p['agent'] ?? '';
    (panes[id] ??= []).add({
      'id': p['pane_id'],
      'label': p['label'] ?? name,
      'active': p['pane_id'] == layouts[id]?['focused_pane_id'],
      'state': p['agent_status'] ?? 'unknown',
      'name': name,
    });
  }
  final tabs = <Map>[];
  for (final t in snapshot['tabs']) {
    final id = t['tab_id'] as String;
    final w = groups[t['workspace_id']];
    final list = panes[id] ?? [];
    final folder = folders[id] ?? '';
    final number = t['number'];
    final label = t['label'] ?? '';
    final unnamed = label == '' || label == '$number' || label == 'Tab $number';
    tabs.add({
      'id': id,
      'workspaceId': t['workspace_id'],
      'workspace': w['label'] ?? 'Workspace ${w['number']}',
      'number': t['number'],
      'label': unnamed ? (folder.isEmpty ? 'Tab $number' : folder) : label,
      'agent': '',
      'state': t['agent_status'] ?? 'unknown',
      'folder': folder,
      'panes': list,
      'agents': [
        for (final p in list)
          if (p['name'] != '' || p['state'] != 'unknown')
            {
              'name': p['name'] == '' ? 'Agent' : p['name'],
              'state': p['state'],
              'paneId': p['id'],
            },
      ],
    });
  }
  return jsonEncode({
    'generation': generation,
    'active': snapshot['focused_tab_id'],
    'tabs': tabs,
  });
}
