part of 'shell_page.dart';

extension _HerdrDetection on _ShellPageState {
  void browseFromTerminal() {
    final nav = navigationKey.currentState;
    if (nav != null) {
      nav.browse();
      return;
    }
    final active = connection;
    if (active == null || !live) return;
    browseRequested = true;
    unawaited(detectHerdr(active, screenGeneration));
  }

  Future<void> detectHerdr(
    ShellConnection active,
    int generation, {
    int retries = 1,
  }) async {
    if (widget.terminalOnly) return;
    bool current() =>
        mounted &&
        !closing &&
        live &&
        foreground &&
        identical(active, connection) &&
        generation == screenGeneration &&
        terminal.isUsingAltBuffer &&
        herdrSession == null;
    if (!current() || detecting == generation) return;
    detecting = generation;
    detectionRetry?.cancel();
    String? name;
    try {
      name = await active.foregroundHerdr(terminalId);
    } on Object {
      // SSH servers may restrict command channels. Preserve the working PTY.
    } finally {
      if (detecting == generation) detecting = null;
    }
    if (!mounted || !current()) return;
    if (name == null) {
      if (retries > 0) {
        detectionRetry = Timer(
          const Duration(seconds: 1),
          () => detectHerdr(active, generation, retries: retries - 1),
        );
      } else if (browseRequested) {
        browseRequested = false;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not verify Herdr on this SSH session. Tap switch to retry.',
            ),
          ),
        );
      }
      return;
    }
    if (!herdrEnabled) {
      herdrEnabled = true;
      unawaited(
        widget.prefs
            .setBool(widget.endpoint.pluginKey, true)
            .catchError((_) => false),
      );
    }
    viewport.value = null;
    updateHerdr(name);
    rememberSession(name);
    unawaited(openPendingLink());
    if (browseRequested) {
      browseRequested = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            identical(active, connection) &&
            generation == screenGeneration) {
          navigationKey.currentState?.browse();
        }
      });
    }
  }
}
