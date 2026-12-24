import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../domain/endpoint.dart';
import '../../domain/tailnet_host.dart';
import 'connection_failure.dart';
import 'herdr_source.g.dart';
import 'image_upload.dart';
import 'session_catalog.dart';

part 'herdr_direct.dart';

class ShellConnection {
  SSHClient? _client;
  SSHSession? _session;
  bool _closed = false;
  bool supportsHerdr = false;
  String? _plugin;

  String? _directStamp;
  String? _generation;
  // The bundled helper runs over authenticated SSH for configured or verified
  // foreground Herdr sessions. It contains no credentials.
  @visibleForTesting
  static String herdrCommand() {
    final encoded = base64Encode(zlib.encode(utf8.encode(herdrSource)));
    return '''exec python3 -c 'import base64,zlib;exec(zlib.decompress(base64.b64decode("$encoded")))' ''';
  }

  Future<SSHSession> open({
    required Endpoint endpoint,
    required String secret,
    required String? keyText,
    required SSHHostkeyVerifyHandler verify,
    required int columns,
    required int rows,
    String? terminalId,
    String? resumeSession,
    String? resumeGeneration,
    bool startHerdr = false,
    Future<String?> Function(List<String>)? selectSession,
    String? directSession,
  }) async {
    List<SSHKeyPair>? identities;
    if (keyText != null) {
      try {
        identities = SSHKeyPair.fromPem(
          keyText,
          secret.isEmpty ? null : secret,
        );
      } catch (_) {
        throw const ConnectionFailure(
          'Could not unlock this key. Check the key file and passphrase.',
        );
      }
    }
    final socket = await SSHSocket.connect(
      endpoint.host,
      endpoint.port,
      timeout: const Duration(seconds: 12),
    );
    if (_closed) {
      socket.destroy();
      throw const ConnectionFailure('Connection cancelled.');
    }
    final client = _client = SSHClient(
      socket,
      username: endpoint.user,
      identities: identities,
      onPasswordRequest: keyText == null ? () => secret : null,
      onVerifyHostKey: verify,
      keepAliveInterval:
          null, // The foreground heartbeat checks both replies and shell output.
      authTimeout: const Duration(minutes: 2),
    );
    // The handshake and channel report errors separately from the transport.
    unawaited(client.done.catchError((Object _) {}));
    await client.authenticated;
    final pty = SSHPtyConfig(
      type: 'xterm-256color',
      width: columns,
      height: rows,
    );
    if (selectSession != null) {
      List<String> sessions;
      try {
        final result = await client
            .runWithResult(SessionCatalog.list, stderr: false)
            .timeout(const Duration(seconds: 10));
        if (result.exitCode != 0) {
          throw const ConnectionFailure(
            'Could not list Herdr sessions. Try Open SSH shell and run herdr.',
          );
        }
        sessions = SessionCatalog.running(result.stdout);
      } on FormatException {
        throw const ConnectionFailure(
          'Unexpected Herdr response. Try Open SSH shell.',
        );
      }
      if (_closed) throw const ConnectionFailure('Connection cancelled.');
      final choice = await selectSession(sessions);
      if (_closed || choice == null) {
        throw const ConnectionFailure('Connection cancelled.');
      }
      if (choice != 'default' && !sessions.contains(choice)) {
        throw const ConnectionFailure('Unknown Herdr session.');
      }
      directSession = choice;
      resumeSession = choice;
      startHerdr = choice == 'default';
    }
    if (terminalId != null) {
      if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId) ||
          (resumeSession != null && !_sessionName.hasMatch(resumeSession)) ||
          (resumeGeneration != null &&
              (resumeSession == null ||
                  !validGeneration.hasMatch(resumeGeneration)))) {
        throw const ConnectionFailure('Invalid terminal session.');
      }
      try {
        _plugin = herdrCommand();
        // Python's first launch on a fresh host can outlast a normal RPC.
        final version = await client
            .runWithResult('${_plugin}protocol')
            .timeout(const Duration(seconds: 24));
        supportsHerdr =
            version.exitCode == 0 &&
            utf8.decode(version.stdout).trim() == 'relay-local-v1';
      } on TimeoutException {
        // An interrupted reattach should retry instead of opening a different shell.
        if (resumeSession != null) rethrow;
      } on SSHChannelRequestError {
        // Some servers permit shell but not exec requests.
      } on SSHChannelOpenError {
        // The shell channel may still be available.
      }
    }
    final command = startHerdr && resumeGeneration == null
        ? 'shell-start'
        : 'shell';
    final resume = [?resumeSession, ?resumeGeneration];
    final session = supportsHerdr
        ? client.execute(
            '$_plugin$command ${[terminalId, ...resume].join(' ')}',
            pty: pty,
          )
        : directSession != null && resumeGeneration == null
        ? client.execute(SessionCatalog.launch(directSession), pty: pty)
        : client.shell(pty: pty);
    return _session = await session.timeout(const Duration(seconds: 15));
  }

  static final validGeneration = RegExp(r'^\d{1,24}:\d{1,24}:\d{1,24}$');
  static final _sessionName = RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,63}$');

  Future<String?> tailnetHosts() async {
    final reply = await _client!
        .runWithResult('${_plugin}hosts')
        .timeout(const Duration(seconds: 6));
    if (reply.exitCode != 0 || reply.stdout.length > 16384) return null;
    final data = utf8.decode(reply.stdout);
    TailnetHost.decode(data);
    return data;
  }

  Future<String> herdrTabs(
    String terminalId,
    String session, [
    String? target,
  ]) async {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId) ||
        !_sessionName.hasMatch(session) ||
        (target != null &&
            !RegExp(r'^w[0-9A-Za-z]+:t[0-9A-Za-z]+$').hasMatch(target))) {
      throw const ConnectionFailure('Invalid Herdr tab.');
    }
    if (!supportsHerdr) return _directTabs(session, target);
    final result = await _client!
        .runWithResult(
          '${_plugin}tabs ${[terminalId, session, ?target].join(' ')}',
        )
        .timeout(const Duration(seconds: 7));
    if (result.exitCode != 0 || result.stdout.length > 512 * 1024) {
      throw const ConnectionFailure('Could not read Herdr tabs.');
    }
    return utf8.decode(result.stdout);
  }

  Future<Map<String, dynamic>> herdrControl(
    String terminalId,
    String session,
    String generation,
    Map<String, Object> request,
  ) async {
    if (!supportsHerdr ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId) ||
        !_sessionName.hasMatch(session) ||
        !validGeneration.hasMatch(generation)) {
      throw const ConnectionFailure('Invalid Herdr destination.');
    }
    final input = utf8.encode('${jsonEncode(request)}\n');
    if (input.length > 65535) throw const FormatException();
    final channel = await _client!
        .execute('${_plugin}control $terminalId $session $generation')
        .timeout(const Duration(seconds: 7));
    try {
      unawaited(channel.stderr.drain<void>().catchError((Object _) {}));
      channel.write(input);
      final bytes = <int>[];
      await for (final chunk in channel.stdout.timeout(
        const Duration(seconds: 9),
      )) {
        if (bytes.length + chunk.length > 512 * 1024) {
          throw const FormatException();
        }
        bytes.addAll(chunk);
      }
      await channel.done.timeout(const Duration(seconds: 2));
      if (channel.exitCode != 0) {
        throw const ConnectionFailure('Herdr action failed.');
      }
      return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } finally {
      channel.close();
    }
  }

  Future<String?> foregroundHerdr(String terminalId) async {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId)) return null;
    _directStamp = _generation = null;
    if (!supportsHerdr) {
      final found = await _probe();
      _directStamp = found.stamp;
      _plugin = herdrCommand();
      try {
        final reply = await _client!
            .runWithResult(
              '${_plugin}bind $terminalId ${found.session} ${found.tty} ${found.owner}',
              stderr: false,
            )
            .timeout(const Duration(seconds: 24));
        final generation = utf8.decode(reply.stdout).trim();
        if (reply.exitCode == 0 && validGeneration.hasMatch(generation)) {
          _generation = generation;
          supportsHerdr = true;
        }
      } on Object {
        // Direct CLI tabs and completion checks also work without Python.
      }
      return found.session;
    }
    final reply = await _client!
        .runWithResult('${_plugin}detect $terminalId')
        .timeout(const Duration(seconds: 6));
    if (reply.exitCode != 0 || reply.stdout.isEmpty) return null;
    final parts = utf8.decode(reply.stdout).trim().split(' ');
    if (parts.length != 2 ||
        !_sessionName.hasMatch(parts.first) ||
        !validGeneration.hasMatch(parts.last)) {
      return null;
    }
    _generation = parts.last;
    return parts.first;
  }

  /// Read Herdr's own monotonic counters over this authenticated SSH session.
  /// No subscription, agent transcript, Python installation or open port.
  Future<String> completionSnapshot(String session) async {
    final generation = _generation;
    final reply = await _probe(
      session: session,
      stamp: _directStamp,
      command: r'"$bin" agent list',
    );
    if (generation != null) {
      final parts = generation.split(':');
      parts[2] = (int.parse(parts[2]) ~/ 1000000000).toString();
      if (parts.join(':') != reply.stamp) {
        throw const ConnectionFailure('Herdr session changed.');
      }
    }
    final agents = reply.result['agents'] as List;
    if (agents.length > 256) throw const FormatException();
    final panes = <String, int>{};
    for (final agent in agents) {
      final id = agent['pane_id'] as String;
      final count = (agent['completion_seq'] ?? 0) as int;
      if (count < 0 || !RegExp(r'^w[0-9a-zA-Z]+:p[0-9a-zA-Z]+$').hasMatch(id)) {
        throw const FormatException();
      }
      if (count > (panes[id] ?? -1)) panes[id] = count;
    }
    return jsonEncode({
      'generation': generation ?? reply.stamp,
      'panes': panes,
      'keys': {},
    });
  }

  /// Saves a pasted image on the SSH host and returns its absolute path.
  Future<String> uploadImage(Uint8List bytes, String type) async {
    final client = _client;
    if (client == null) throw const ConnectionFailure('Disconnected');
    if (bytes.isEmpty || bytes.length > ImageUpload.maxBytes) {
      throw const ConnectionFailure('Images must be smaller than 20 MB.');
    }
    final channel = await client
        .execute(ImageUpload.command(type))
        .timeout(const Duration(seconds: 10));
    try {
      unawaited(channel.stderr.drain<void>().catchError((Object _) {}));
      final output = <int>[];
      final reading = channel.stdout.forEach((chunk) {
        if (output.length + chunk.length > 4096) throw const FormatException();
        output.addAll(chunk);
      });
      // Errors surface when awaited below, not as uncaught zone errors.
      unawaited(reading.catchError((Object _) {}));
      channel.write(bytes);
      // The host replies only after end of input, so the read below waits.
      unawaited(channel.stdin.close().catchError((Object _) {}));
      // Allow a slow phone uplink about 64 KB/s for a large photo.
      await reading.timeout(Duration(seconds: 30 + bytes.length ~/ 65536));
      await channel.done.timeout(const Duration(seconds: 5));
      if (channel.exitCode == 3) {
        throw const ConnectionFailure('Images must be smaller than 20 MB.');
      }
      if (channel.exitCode != 0) {
        throw const ConnectionFailure(
          'Could not save the image on the server.',
        );
      }
      return ImageUpload.path(output, type);
    } on FormatException {
      throw const ConnectionFailure('Could not save the image on the server.');
    } on TimeoutException {
      throw const ConnectionFailure('Sending the image timed out.');
    } finally {
      channel.close();
    }
  }

  Future<void> checkAlive() async {
    final client = _client;
    if (client == null) throw const ConnectionFailure('Disconnected');
    await client.ping();
  }

  Future<String> focusCompletion(
    String terminalId,
    String session,
    String generation,
    String pane,
  ) async {
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId) ||
        !_sessionName.hasMatch(session) ||
        !validGeneration.hasMatch(generation) ||
        !RegExp(r'^w[0-9a-zA-Z]+:p[0-9a-zA-Z]+$').hasMatch(pane)) {
      throw const ConnectionFailure('Invalid notification destination.');
    }
    if (!supportsHerdr) {
      return _focusDirect(session, generation, pane);
    }
    final result = await _client!
        .runWithResult('${_plugin}focus $terminalId $session $generation $pane')
        .timeout(const Duration(seconds: 8));
    final tab = utf8.decode(result.stdout).trim();
    if (result.exitCode != 0 ||
        !RegExp(r'^w[0-9a-zA-Z]+:t[0-9a-zA-Z]+$').hasMatch(tab)) {
      throw const ConnectionFailure('This Herdr pane is no longer available.');
    }
    return tab;
  }

  Future<SSHSession> watchHerdr(
    String terminalId,
    String session,
    bool? previews,
  ) async {
    if (!supportsHerdr ||
        !RegExp(r'^[0-9a-f]{32}$').hasMatch(terminalId) ||
        !_sessionName.hasMatch(session)) {
      throw const ConnectionFailure('Invalid Herdr session.');
    }
    if (previews == null) {
      return _client!.execute('${_plugin}status $terminalId $session');
    }
    final mode = previews ? 'preview' : 'basic';
    return _client!.execute('${_plugin}watch $terminalId $session $mode');
  }

  void close() {
    _closed = true;
    _session?.close();
    _client?.close();
  }
}
