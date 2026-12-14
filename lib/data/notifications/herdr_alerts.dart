import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';

import '../../domain/endpoint.dart';
import '../../domain/terminal_alert_source.dart';
import '../ssh/shell_connection.dart';

/// The event channel shares the authenticated SSH transport but never parses
/// terminal escape sequences or accepts commands from terminal output.
class HerdrAlerts implements TerminalAlertSource {
  HerdrAlerts(
    this.connection,
    this.terminalId,
    this.session,
    Endpoint endpoint,
    String pin,
  ) : identity = jsonEncode(['herdr', endpoint.pluginKey, pin, session]);

  final ShellConnection connection;
  final String terminalId;
  final String session;
  @override
  final String identity;
  @override
  String get label => 'Herdr · $session';

  @override
  Object get transport => connection;

  @override
  String? get previewDescription => !connection.supportsHerdr
      ? null
      : 'Only sends a matching Codex or Claude reply from your SSH host. The text may appear on your lock screen.';

  @override
  Stream<CompletionFrame> watch(AlertMode mode, CompletionFrame? previous) {
    if (mode == AlertMode.off) return const Stream.empty();
    if (mode == AlertMode.preview && connection.supportsHerdr) {
      return _stream(true, previous).map(CompletionFrame.decode);
    }
    return pollCompletions(() async {
      try {
        return CompletionFrame.decode(
          await connection.completionSnapshot(session),
        );
      } on Object {
        // A configured shell may be able to reach the socket even if the
        // non-interactive SSH environment does not expose the Herdr CLI.
        if (!connection.supportsHerdr) rethrow;
        return _stream(false, previous).map(CompletionFrame.decode).first;
      }
    }, previous);
  }

  Stream<String> statuses() => _stream(null, null);

  Stream<String> _stream(bool? previews, CompletionFrame? previous) {
    SSHSession? channel;
    StreamSubscription<String>? reader;
    final events = StreamController<String>();
    bool cancelled = false;
    Future<void> open() async {
      try {
        final ssh = await connection.watchHerdr(terminalId, session, previews);
        channel = ssh;
        unawaited(ssh.done.catchError((Object _) {}));
        if (cancelled) {
          ssh.close();
          return;
        }
        unawaited(ssh.stderr.drain<void>().catchError((Object _) {}));
        reader = _lines(
          ssh.stdout,
        ).listen(events.add, onError: events.addError, onDone: events.close);
        if (previews != null) {
          ssh.write(utf8.encode('${previous?.cursor ?? '{}'}\n'));
        }
      } on Object catch (error) {
        if (!cancelled) events.addError(error);
      }
    }

    events.onListen = () => unawaited(open());
    events.onPause = () => reader?.pause();
    events.onResume = () => reader?.resume();
    events.onCancel = () {
      cancelled = true;
      channel?.close();
      return reader?.cancel();
    };
    return events.stream.timeout(const Duration(seconds: 40));
  }

  static Stream<CompletionFrame> frames(Stream<List<int>> chunks) =>
      _lines(chunks).map(CompletionFrame.decode);

  static Stream<String> _lines(Stream<List<int>> chunks) async* {
    final bytes = <int>[];
    await for (final chunk in chunks) {
      for (final byte in chunk) {
        if (byte == 10) {
          yield utf8.decode(bytes);
          bytes.clear();
        } else {
          if (bytes.length >= 600 * 1024) {
            throw const FormatException('Oversized event');
          }
          bytes.add(byte);
        }
      }
    }
    if (bytes.isNotEmpty) throw const FormatException('Incomplete event');
  }
}

/// An immediate baseline and one outstanding check at most. Keep counters
/// through temporary agent disappearance so an old turn cannot fire twice.
Stream<CompletionFrame> pollCompletions(
  Future<CompletionFrame> Function() fetch,
  CompletionFrame? previous,
) {
  final events = StreamController<CompletionFrame>();
  Timer? timer;
  bool busy = false;
  Future<void> poll() async {
    if (busy || !events.hasListener || events.isPaused) return;
    busy = true;
    try {
      final fresh = await fetch();
      if (!events.hasListener) return;
      final old = previous;
      final counts = {...fresh.panes};
      if (old != null && old.generation == fresh.generation) {
        for (final entry in old.panes.entries) {
          final count = counts[entry.key];
          if ((count == null && counts.length < 256) ||
              (count != null && entry.value > count)) {
            counts[entry.key] = entry.value;
          }
        }
      }
      final next = CompletionFrame(
        fresh.generation,
        counts,
        const {},
        const {},
      );
      // Every successful check contributes progress to a user-started
      // watch. Unchanged frames do not write storage or trigger alerts.
      events.add(next);
      previous = next;
    } on Object catch (error, stack) {
      if (events.hasListener) events.addError(error, stack);
    } finally {
      busy = false;
    }
  }

  events.onListen = () {
    timer = Timer.periodic(
      const Duration(seconds: 10),
      (_) => unawaited(poll()),
    );
    unawaited(poll());
  };
  events.onCancel = () => timer?.cancel();
  return events.stream;
}
