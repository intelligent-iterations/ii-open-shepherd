part of 'connect_page.dart';

extension _SavedConnections on _ConnectPageState {
  Future<void> setStartup(bool enabled) async {
    final ep = selected;
    update(() => choices[ep.autoHerdrKey] = enabled);
    final pin = prefs?.getString(ep.pinKey);
    if (prefs == null || (enabled && !logins.any((s) => s.matches(ep, pin)))) {
      // First-time opt-in is committed after the login has been saved.
      return;
    }
    try {
      if (await prefs!.setBool(ep.autoHerdrKey, enabled)) return;
    } catch (_) {
      // Report a failed write even when the preferences cache has changed.
    }
    if (mounted) {
      update(
        () => error =
            'Could not save the Herdr startup setting. Unlock your device and retry.',
      );
    }
  }

  Future<void> openShell(
    Endpoint ep,
    String password,
    String? key, {
    String? savedPin,
    required bool tui,
    bool startup = false,
  }) async {
    final destination = NotificationLinks.pending.value;
    final herdr = mobileUI(ep);
    final peers = herdr && option('peers.${ep.pluginKey}');
    if (destination != null && (!herdr || !destination.matches(ep, prefs!))) {
      NotificationLinks.clear(destination);
    }
    final save = remember && savedPin == null;
    Future<void>? saving;
    final opened = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ShellPage(
          endpoint: ep,
          secret: password,
          keyText: key,
          prefs: prefs!,
          requiredPin: savedPin,
          herdr: herdr,
          pickSession: tui,
          plainLogin: !tui && !startup && destination == null,
          terminalOnly: !herdr,
          autoHerdr:
              herdr && (save || savedPin != null) && option(ep.autoHerdrKey),
          discoverPeers: peers,
          onAuthenticated: !save
              ? null
              : (pin) {
                  return saving ??= SavedLogin(
                    ep,
                    pin,
                    key != null,
                  ).save(password, key);
                },
        ),
      ),
    );
    if (!mounted) return;
    if (prefs!.getBool(ep.pluginKey) == true) {
      choices.remove(ep.pluginKey);
    }
    if (opened == true || saving != null) {
      draftMobileUI = null;
      secret.clear();
      keyText = keyName = null;
      showSecret = false;
    }
    if (saving != null) {
      try {
        await saving;
        await refreshLogins();
      } catch (_) {
        if (mounted) {
          update(() => error = 'This login could not be saved on your device.');
        }
      }
    }
  }

  Future<void> refreshLogins() async {
    try {
      final saved = await SavedLogin.list();
      if (mounted) {
        update(() {
          logins = saved;
          storageWarning = false;
        });
      }
    } on MissingPluginException {
      // Widget tests may provide only a memory-backed preferences store.
      if ((Platform.isIOS || Platform.isAndroid) && mounted) {
        update(() => storageWarning = true);
      }
    } catch (_) {
      if (mounted) update(() => storageWarning = true);
    }
  }

  Future<void> reconnect(SavedLogin login, {bool startup = false}) async {
    if (busy || prefs == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final ep = login.endpoint;
    final pin = prefs!.getString(ep.pinKey);
    if (!login.matches(ep, pin)) {
      update(
        () => error =
            'Saved host key no longer matches. Check the server before signing in again.',
      );
      return;
    }
    update(() {
      busy = true;
      error = null;
      secret.clear();
      keyName = keyText = null;
      showSecret = false;
    });
    try {
      final account = await login.unlock(pin);
      if (!mounted) return;
      selectHost(ep.host, ep.port, ep.user);
      await openShell(
        ep,
        account.secret,
        account.keyText,
        savedPin: pin,
        startup: startup,
        tui: !startup && (prefs!.getBool('tui.${ep.pluginKey}') ?? false),
      );
    } catch (_) {
      if (mounted) {
        update(
          () => error =
              'Could not open this saved login. Unlock your device and try again.',
        );
      }
    } finally {
      if (mounted) finishConnection();
    }
  }

  Future<void> forget(SavedLogin login) async {
    final remove = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forget saved login?'),
        content: Text(
          'Remove the login for ${login.label} from this device? The app will keep the trusted host fingerprint.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              'Forget',
              style: TextStyle(color: context.colors.error),
            ),
          ),
        ],
      ),
    );
    if (!mounted || remove != true || busy) return;
    update(() => busy = true);
    try {
      await login.forget();
      choices.remove(login.endpoint.autoHerdrKey);
      await prefs!.remove(login.endpoint.autoHerdrKey);
      await prefs!.remove('tui.${login.endpoint.pluginKey}');
      if (!mounted) return;
      update(() {
        logins.remove(login);
        if (selected.pluginKey == login.endpoint.pluginKey) {
          selectHost('', 22, '');
          secret.clear();
          keyText = keyName = null;
          useKey = showSecret = false;
        }
      });
      final last = Endpoint(
        prefs!.getString('host') ?? '',
        prefs!.getInt('port') ?? 22,
        prefs!.getString('user') ?? '',
      );
      if (last.pluginKey == login.endpoint.pluginKey) {
        for (final key in ['host', 'user', 'port']) {
          await prefs!.remove(key);
        }
      }
    } catch (_) {
      if (mounted) {
        update(
          () => error =
              'Could not remove this login. Try again after unlocking your device.',
        );
      }
    } finally {
      if (mounted) update(() => busy = false);
    }
  }

  List<Widget> savedConnections() {
    final pending = NotificationLinks.pending.value;
    final matching = logins
        .where(
          (login) =>
              pending != null && login.matches(pending.endpoint, pending.pin),
        )
        .firstOrNull;
    final ordered = [?matching, ...logins.where((item) => item != matching)];
    return [
      if (storageWarning)
        const _ErrorBanner(
          'Saved logins unavailable. Reopen the app after unlocking your device.',
        ),
      if (ordered.isNotEmpty) ...[
        const _SectionLabel('Saved on this device'),
        for (final login in ordered.take(showAll ? ordered.length : 2))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: context.colors.surface,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                contentPadding: const EdgeInsets.only(left: 16, right: 4),
                leading: Icon(
                  login.usesKey
                      ? Icons.key_rounded
                      : Icons.lock_outline_rounded,
                  color: context.colors.accent,
                  size: 22,
                ),
                title: Text(
                  login.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  login == matching
                      ? 'Reconnect to open alert'
                      : prefs!.getBool('tui.${login.endpoint.pluginKey}') ==
                            true
                      ? 'Choose a Herdr session'
                      : 'Tap to reconnect',
                  style: TextStyle(color: context.colors.live),
                ),
                onTap: busy ? null : () => reconnect(login),
                trailing: IconButton(
                  tooltip: 'Forget ${login.label}',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: context.colors.subtle,
                    size: 21,
                  ),
                  onPressed: busy ? null : () => forget(login),
                ),
              ),
            ),
          ),
        if (ordered.length > 2)
          TextButton(
            onPressed: () => update(() => showAll = !showAll),
            child: Text(
              showAll ? 'Show less' : 'Show all ${ordered.length} logins',
            ),
          ),
        const SizedBox(height: 12),
      ],
    ];
  }
}
