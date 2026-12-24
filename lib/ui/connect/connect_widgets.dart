part of 'connect_page.dart';

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Semantics(
        header: true,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: context.colors.subtle,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }
}

class _KeyPicker extends StatelessWidget {
  const _KeyPicker({required this.name, required this.onTap});
  final String? name;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final chosen = name != null;
    return Semantics(
      button: true,
      label: chosen ? 'Private key $name. Choose another file' : null,
      excludeSemantics: chosen,
      child: Material(
        color: context.colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: chosen
                ? context.colors.live.withValues(alpha: 0.45)
                : context.colors.highlightMed,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    chosen ? Icons.check_circle_rounded : Icons.key_rounded,
                    color: chosen ? context.colors.live : context.colors.accent,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          name ?? 'Choose key from Files',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            fontFamily: chosen ? monoFamily : null,
                            fontFamilyFallback: chosen ? monoFallback : null,
                          ),
                        ),
                        if (!chosen) ...[
                          const SizedBox(height: 2),
                          Text(
                            'OpenSSH or PEM, under 64 KB',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.colors.subtle,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  chosen
                      ? Text(
                          'Change',
                          style: TextStyle(
                            color: context.colors.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : Icon(
                          Icons.folder_open_rounded,
                          color: context.colors.subtle,
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner(this.message);
  final String message;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: context.colors.error.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: context.colors.error.withValues(alpha: 0.4),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.only(top: 1),
              child: Icon(
                Icons.error_outline_rounded,
                color: context.colors.error,
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: context.colors.text,
                  fontSize: 15,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void showPrivacy(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Privacy and connections',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 16),
            const Text(
              'Open Shepherd uses the MIT license. We collect no personal details, connection history or terminal output. The app has no sign-up or analytics.',
            ),
            const SizedBox(height: 16),
            const Text(
              'SSH goes directly to your server. It must be reachable, but a local server works without internet. Nearby server discovery uses Bonjour on your local network. Your server may keep its own logs.',
            ),
            const SizedBox(height: 16),
            const Text(
              'Saved logins and settings are encrypted on this device and excluded from backups. Anyone using the unlocked app can connect with a saved login. Use Forget to remove it.',
            ),
            const SizedBox(height: 16),
            const Text(
              'Open Herdr lists sessions over SSH. Mobile UI is on by default. It detects Herdr and can run a temporary Python helper that records a terminal ID on your server. By default, alerts use the helper to read the final reply from matching Codex or Claude logs. Previews can appear on your lock screen. Tap the bell and choose Completion only to skip log access.',
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    ),
  );
}

extension _ConnectHeader on _ConnectPageState {
  Widget header(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.asset(
          'assets/mark.png',
          width: 44,
          height: 44,
          excludeFromSemantics: true,
        ),
      ),
      const SizedBox(width: 12),
      Flexible(
        child: Text(
          'Open Shepherd',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
      ),
    ],
  );
}

extension _MobileMode on _ConnectPageState {
  bool mobileUI(Endpoint ep) =>
      choices[ep.pluginKey] ??
      prefs?.getBool(ep.pluginKey) ??
      draftMobileUI ??
      true;

  Future<void> changeMobileUI(bool enabled) async {
    final ep = selected;
    if (!enabled) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Use the native Herdr TUI?'),
          content: const Text(
            'The native TUI gives you direct control of Herdr. Scrolling and switching panes may feel slower on a phone.\n\n'
            'Mobile UI makes tabs and panes easier to use by touch. Switching it off disables agent notifications and automatic startup. You can turn it back on here.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Use native TUI'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep Mobile UI'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true || selected.pluginKey != ep.pluginKey) {
        return;
      }
    }

    // A choice made before entering the address follows the unfinished form.
    // Never carry it over an existing account's explicit preference.
    update(() {
      if (ep.host.isEmpty || ep.user.isEmpty) draftMobileUI = enabled;
      choices[ep.pluginKey] = enabled;
    });
    if (!enabled) await setStartup(false);
    final store = prefs;
    if (store == null ||
        ep.user.isEmpty ||
        store.getString(ep.pinKey) == null) {
      return;
    }
    try {
      if (await store.setBool(ep.pluginKey, enabled)) return;
    } catch (_) {
      // Retain the choice in memory even if the encrypted store is unavailable.
    }
    if (mounted) update(() => error = 'Could not save the Mobile UI setting.');
  }
}
