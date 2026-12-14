import 'dart:async';

/// Detects an unresponsive SSH session while the app is in the foreground.
class SessionHeartbeat {
  SessionHeartbeat({required this.ping, required this.onLost});

  final Future<void> Function() ping;
  final void Function() onLost;
  Timer? _timer;
  Timer? _recheckDeadline;
  Object? _pendingProbe;
  bool _received = false;
  int _silentIntervals = 0;

  void resume({bool afterLongPause = false}) {
    if (_timer != null) return;
    _received = false;
    _silentIntervals = 0;
    _timer = Timer.periodic(const Duration(seconds: 25), (_) => _tick());
    if (afterLongPause) {
      recheck();
    } else {
      unawaited(_probe());
    }
  }

  void pause() {
    _timer?.cancel();
    _timer = null;
    _recheckDeadline?.cancel();
    _recheckDeadline = null;
  }

  void receivedData() {
    _received = true;
    // Ongoing shell output should keep a busy connection alive. A single
    // buffered packet from before suspension buys only one more interval.
    if (_recheckDeadline != null) _armDeadline();
  }

  void _armDeadline() {
    _recheckDeadline?.cancel();
    _recheckDeadline = Timer(const Duration(seconds: 15), _lost);
  }

  /// A pong queued before the path changed cannot confirm the new path.
  void recheck() {
    if (_timer == null || _recheckDeadline != null) return;
    _armDeadline();
    unawaited(_probe(fresh: true));
  }

  void _lost() {
    pause();
    onLost();
  }

  void _tick() {
    _silentIntervals = _received ? 0 : _silentIntervals + 1;
    _received = false;
    if (_silentIntervals >= 3 && _recheckDeadline == null) {
      _lost();
      return;
    }
    unawaited(_probe());
  }

  Future<void> _probe({bool fresh = false}) async {
    if (_pendingProbe != null && !fresh) return;
    final probe = Object();
    _pendingProbe = probe;
    try {
      await ping();
      if (!identical(_pendingProbe, probe)) return;
      _received = true;
      _recheckDeadline?.cancel();
      _recheckDeadline = null;
    } catch (_) {
      // A closed transport also ends the shell. Allow an open one to recover.
    } finally {
      if (identical(_pendingProbe, probe)) _pendingProbe = null;
    }
  }
}
