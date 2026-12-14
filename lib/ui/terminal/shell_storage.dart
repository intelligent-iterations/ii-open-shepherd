part of 'shell_page.dart';

extension _ShellStorage on _ShellPageState {
  Future<void> refreshTailnetHosts(ShellConnection active) async {
    try {
      final data = await active.tailnetHosts();
      if (data != null && mounted && identical(connection, active)) {
        await widget.prefs.setString(
          '$directoryKey.${widget.endpoint.pluginKey}',
          data,
        );
      }
    } catch (_) {
      // Discovery is optional on hosts without Tailscale.
    }
  }

  Future<void> persistLogin(Future<void> Function(String) save) async {
    try {
      final pin = verifiedPin;
      if (pin == null ||
          pin != widget.prefs.getString(widget.endpoint.pinKey)) {
        throw StateError('Unverified host');
      }
      await save(pin);
      if (!await widget.prefs.setBool(
        widget.endpoint.autoHerdrKey,
        widget.autoHerdr,
      )) {
        throw StateError('Could not save startup preference');
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Connected, but your login could not be saved on this device.',
            ),
          ),
        );
      }
    }
  }

  Future<void> saveEndpoint(bool firstLogin) async {
    final save = widget.onAuthenticated;
    if (firstLogin && save != null) {
      // Start immediately so closing the shell waits for the pending write.
      unawaited(persistLogin(save));
    }
    try {
      await Future.wait([
        widget.prefs.setBool(widget.endpoint.pluginKey, herdrEnabled),
        if (widget.requiredPin != null)
          widget.prefs.setBool(widget.endpoint.autoHerdrKey, widget.autoHerdr),
        if (!widget.herdr || !widget.discoverPeers)
          widget.prefs.remove('$directoryKey.${widget.endpoint.pluginKey}'),
        widget.prefs.setBool(
          'peers.${widget.endpoint.pluginKey}',
          widget.discoverPeers,
        ),
        if (widget.onAuthenticated != null || widget.requiredPin != null) ...[
          if (widget.pickSession || widget.onAuthenticated != null)
            widget.prefs.setBool(
              'tui.${widget.endpoint.pluginKey}',
              widget.pickSession,
            ),
          widget.prefs.setString('host', widget.endpoint.host),
          widget.prefs.setString('user', widget.endpoint.user),
          widget.prefs.setInt('port', widget.endpoint.port),
        ],
      ]);
    } catch (_) {
      /* The shell can stay open if preferences become unavailable. */
    }
  }
}
