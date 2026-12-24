part of 'connect_page.dart';

extension _ConnectionForm on _ConnectPageState {
  List<Widget> fields(BuildContext context) {
    return [
      if (!busy && NotificationLinks.pending.value != null)
        ListTile(
          leading: const Icon(Icons.notifications_active_outlined),
          title: Text(
            'Sign in to open Herdr · ${NotificationLinks.pending.value!.session}',
          ),
          trailing: IconButton(
            tooltip: 'Dismiss notification link',
            icon: const Icon(Icons.close),
            onPressed: () => NotificationLinks.pending.value = null,
          ),
        ),
      if (signingIn) ...[
        Row(
          children: [
            IconButton(
              tooltip: 'Change server',
              onPressed: busy ? null : editServer,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text(
                serverAddress,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        field(
          'Username',
          user,
          validate: (v) => v.isEmpty ? 'Enter your username.' : null,
        ),
        const SizedBox(height: 12),
        ...authenticationFields(),
      ] else ...[
        TextFormField(
          controller: address,
          autocorrect: false,
          enableSuggestions: false,
          enableIMEPersonalizedLearning: false,
          textCapitalization: TextCapitalization.none,
          textInputAction: TextInputAction.next,
          keyboardType: TextInputType.url,
          onChanged: (_) => update(() {
            startupAllowed = false;
            error = null;
          }),
          onFieldSubmitted: pasteAddress,
          decoration: InputDecoration(
            labelText: 'SSH address',
            hintText: 'user@mac.local',
            suffixIcon: IconButton.filled(
              tooltip: 'Continue',
              style: IconButton.styleFrom(foregroundColor: context.colors.base),
              onPressed: busy || prefs == null
                  ? null
                  : () => pasteAddress(address.text),
              icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            ),
            suffixIconConstraints: const BoxConstraints(
              minHeight: 48,
              minWidth: 52,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Tooltip(
            message: browse ? 'Hide nearby hosts' : 'Find nearby hosts',
            child: TextButton.icon(
              icon: Icon(
                browse ? Icons.close : Icons.wifi_find_rounded,
                size: 19,
              ),
              label: Text(browse ? 'Stop search' : 'Find nearby'),
              onPressed: busy || prefs == null ? null : findNearby,
            ),
          ),
        ),
        if (!busy && !demoOpen && prefs != null)
          HostPicker(
            key: ValueKey(browse),
            browse: browse,
            onSelected: selectHost,
            tailnet: mobileUI(selected) && option('peers.${selected.pluginKey}')
                ? TailnetHost.decode(
                    prefs!.getString('$directoryKey.${selected.pluginKey}') ??
                        '[]',
                  )
                : const [],
          ),
        if (!busy && prefs != null) ...savedConnections(),
      ],
      if (error != null) ...[const SizedBox(height: 12), _ErrorBanner(error!)],
      if (signingIn) ...[
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: prefs == null || busy ? null : () => connect(),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          icon: const Icon(Icons.terminal_rounded),
          label: const Text('Open Herdr'),
        ),
        TextButton(
          onPressed: prefs == null || busy ? null : () => connect(tui: false),
          child: const Text('Open SSH shell'),
        ),
      ],
      if (advanced)
        Column(
          key: advancedSection,
          children: [
            const Divider(height: 8),

            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.play_circle_outline_rounded,
                color: context.colors.accent,
              ),
              title: const Text('Try demo session'),
              subtitle: const Text('Offline · No server or sign-in needed'),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: busy ? null : openDemo,
            ),
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.palette_outlined,
                color: context.colors.accent,
              ),
              title: const Text('Theme'),
              subtitle: Text(context.colors.theme.label),
              trailing: const Icon(Icons.chevron_right, size: 18),
              onTap: busy || prefs == null
                  ? null
                  : () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ThemePage(
                          preferences: prefs!,
                          onChanged: widget.onThemeChanged,
                        ),
                      ),
                    ),
            ),
            SwitchListTile.adaptive(
              activeTrackColor: context.colors.accent,
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Mobile UI'),
              subtitle: const Text(
                'Touch controls and alerts. The bell lets you hide reply previews on your lock screen.',
              ),
              value: mobileUI(selected),
              onChanged: busy || prefs == null ? null : changeMobileUI,
            ),
            if (mobileUI(selected))
              SwitchListTile.adaptive(
                activeTrackColor: context.colors.accent,
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Open Herdr at startup'),
                subtitle: Text(
                  canSaveStartup
                      ? 'Reconnect with this saved login.'
                      : 'Save this login to reconnect automatically.',
                ),
                value: canSaveStartup && option(selected.autoHerdrKey),
                onChanged: busy || !canSaveStartup ? null : setStartup,
              ),
            if (mobileUI(selected))
              SwitchListTile.adaptive(
                activeTrackColor: context.colors.accent,
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Show my Tailscale devices'),
                subtitle: const Text(
                  'After sign-in, list online devices known to this SSH account.',
                ),
                value: option('peers.${selected.pluginKey}'),
                onChanged: busy
                    ? null
                    : (value) => update(
                        () => choices['peers.${selected.pluginKey}'] = value,
                      ),
              ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.center,
              children: [
                if (!signingIn) PasteButton(onText: pasteAddress),
                TextButton.icon(
                  icon: const Icon(Icons.shield_outlined, size: 16),
                  label: const Text('Privacy and connections'),
                  onPressed: () => showPrivacy(context),
                ),
              ],
            ),
          ],
        ),
      const SizedBox(height: 8),
    ];
  }

  Widget footer(BuildContext context) => Align(
    alignment: Alignment.bottomRight,
    heightFactor: 1,
    child: Padding(
      padding: const EdgeInsets.only(right: 12, bottom: 6),
      child: Semantics(
        expanded: advanced,
        child: TextButton.icon(
          onPressed: busy ? null : toggleAdvanced,
          icon: Icon(advanced ? Icons.close : Icons.tune_rounded, size: 16),
          style: TextButton.styleFrom(
            foregroundColor: advanced
                ? context.colors.accent
                : context.colors.subtle,
            textStyle: Theme.of(context).textTheme.labelMedium,
            minimumSize: const Size(48, 44),
            padding: const EdgeInsets.symmetric(horizontal: 6),
          ),
          label: const Text('Advanced'),
        ),
      ),
    ),
  );

  List<Widget> authenticationFields() {
    return [
      const _SectionLabel('Authentication'),
      SegmentedButton<bool>(
        expandedInsets: EdgeInsets.zero,
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: false,
            icon: Icon(Icons.password_rounded, size: 18),
            label: Text('Password'),
          ),
          ButtonSegment(
            value: true,
            icon: Icon(Icons.key_rounded, size: 18),
            label: Text('Private key'),
          ),
        ],
        selected: {useKey},
        onSelectionChanged: (s) => update(() {
          useKey = s.single;
          secret.clear();
          showSecret = false;
          error = null;
        }),
      ),
      const SizedBox(height: 14),
      if (useKey) ...[
        _KeyPicker(name: keyName, onTap: pickKey),
        const SizedBox(height: 12),
      ],
      TextFormField(
        controller: secret,
        autofillHints: null,
        enableIMEPersonalizedLearning: false,
        obscureText: !showSecret,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType: TextInputType.visiblePassword,
        textInputAction: TextInputAction.go,
        style: const TextStyle(fontSize: 17),
        decoration: InputDecoration(
          labelText: useKey ? 'Key passphrase (optional)' : 'Password',
          suffixIcon: IconButton(
            tooltip:
                '${showSecret ? 'Hide' : 'Show'} '
                '${useKey ? 'passphrase' : 'password'}',
            onPressed: () => update(() => showSecret = !showSecret),
            icon: Icon(
              showSecret
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
            ),
          ),
        ),
        validator: (v) =>
            !useKey && (v ?? '').isEmpty ? 'Enter your SSH password.' : null,
        onFieldSubmitted: (_) => connect(),
      ),
      const SizedBox(height: 12),
      CheckboxListTile.adaptive(
        contentPadding: EdgeInsets.zero,
        title: const Text('Save on this device'),
        subtitle: Text(
          useKey
              ? 'Encrypt the key and passphrase locally. No sync or backup.'
              : 'Encrypted locally. No sync or backup.',
        ),
        value: remember,
        onChanged: busy
            ? null
            : (value) => update(() => remember = value == true),
      ),
    ];
  }

  Widget field(
    String label,
    TextEditingController controller, {
    String? hint,
    bool numeric = false,
    TextInputType keyboard = TextInputType.text,
    required String? Function(String) validate,
  }) {
    return TextFormField(
      controller: controller,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.none,
      keyboardType: numeric ? TextInputType.number : keyboard,
      inputFormatters: numeric ? [FilteringTextInputFormatter.digitsOnly] : [],
      style: const TextStyle(fontSize: 17),
      decoration: InputDecoration(labelText: label, hintText: hint),
      textInputAction: TextInputAction.next,
      validator: (v) => validate((v ?? '').trim()),
    );
  }
}
