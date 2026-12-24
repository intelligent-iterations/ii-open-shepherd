part of 'shell_page.dart';

extension _ShellView on _ShellPageState {
  Widget buildShell(
    BuildContext context,
    Endpoint ep,
    SharedPreferences prefs,
  ) {
    final media = MediaQuery.of(context);
    // Landscape phones have little vertical room once the keyboard is up.
    final short = media.size.height < 500;
    final inset = media.viewInsets.bottom;
    final keyboardVisible = inset > 0;
    if (keys.observe(inset, landscape: media.size.width > media.size.height)) {
      // Another control opened the system keyboard over the special keys.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) keys.handOff();
      });
    }
    final specialKeys = live && keys.shown;
    final phase = this.phase;
    final fontSize = media.size.shortestSide >= 600
        ? 15.0
        : media.size.shortestSide < 360
        ? 12.0
        : 13.0;

    final session = herdrSession;
    final active = connection;
    // The special keys take the keyboard's place, so the header stays compact.
    final typing = keyboardVisible || specialKeys;
    final compactTabs = short && typing;
    final source = live && session != null && active != null
        ? HerdrAlerts(
            active,
            terminalId,
            session,
            ep,
            prefs.getString(ep.pinKey)!,
          )
        : null;
    final alerts = source == null
        ? null
        : AlertButton(
            source: source,
            prefs: prefs,
            defaultMode: AlertMode.preview,
          );
    final navigation = session != null && active != null && live
        ? HerdrNavigation(
            key: navigationKey,
            preferences: prefs,
            transport: active,
            session: session,
            statuses: active.supportsHerdr ? source!.statuses : null,
            beforeBrowse: () {
              if (keyboardVisible || keys.open) toggleKeyboard(true);
            },
            onLayout: (layout) {
              if (mounted &&
                  identical(active, connection) &&
                  herdrSession == session) {
                viewport.value = layout.current;
              }
            },
            act: !active.supportsHerdr
                ? null
                : (generation, request) async {
                    if (!mounted ||
                        !live ||
                        !identical(active, connection) ||
                        session != herdrSession) {
                      throw const ConnectionFailure('Connection changed.');
                    }
                    final result = await active.herdrControl(
                      terminalId,
                      session,
                      generation,
                      request,
                    );
                    if (mounted &&
                        identical(active, connection) &&
                        session == herdrSession &&
                        result['ok'] == true &&
                        request['action'].toString().endsWith('.focus')) {
                      viewportKey.currentState?.revealFocused();
                    }
                    return result;
                  },
            compact: compactTabs,
            load: (tab) {
              if (tab != null) resetKeyboard();
              return active.herdrTabs(terminalId, session, tab);
            },
          )
        : null;

    final hideBar = navigation != null && compactTabs;
    final toolbarHeight = short || typing ? 44.0 : 56.0;
    return Scaffold(
      backgroundColor: context.colors.base,
      // Keep the bell and its subscription under the same semantics parent
      // when landscape moves the tab picker into the keyboard row.
      appBar: PreferredSize(
        preferredSize: Size.fromHeight(hideBar ? 0 : toolbarHeight),
        child: Offstage(
          offstage: hideBar,
          child: AppBar(
            toolbarHeight: toolbarHeight,
            titleSpacing: 0,
            shape: Border(
              bottom: BorderSide(color: context.colors.highlightMed),
            ),
            leading: IconButton(
              onPressed: back,
              tooltip: 'Close session',
              icon: const Icon(Icons.close_rounded),
            ),
            backgroundColor: context.colors.surface,
            foregroundColor: context.colors.text,
            title: hideBar
                ? null
                : navigation ??
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: keyboardVisible || keys.open
                            ? () => toggleKeyboard(true)
                            : null,
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: _SessionTitle(
                            name: selectedSession == null
                                ? '${ep.user}@${ep.host}'
                                : '$selectedSession · ${ep.host}',
                            phase: phase,
                            status: choosingSession
                                ? "Choose a session"
                                : status,
                            compact: short || typing,
                          ),
                        ),
                      ),
            actions: [?alerts, const SizedBox(width: 4)],
          ),
        ),
      ),
      // The special keys run under the home indicator, as the keyboard does.
      body: SafeArea(
        bottom: !specialKeys,
        child: Column(
          children: [
            Expanded(
              child: ValueListenableBuilder<HerdrTab?>(
                valueListenable: viewport,
                builder: (_, tab, child) => TerminalViewport(
                  key: viewportKey,
                  tab: live && session != null ? tab : null,
                  child: child!,
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Listener(
                        onPointerDown: (_) =>
                            keyboardOpenAtTouchDown = keyboardVisible,
                        child: TerminalView(
                          terminal,
                          key: view,
                          focusNode: focus,
                          autofocus: false,
                          hardwareKeyboardOnly: nativeKeyboard,
                          deleteDetection: true,
                          keyboardType: TextInputType.text,
                          onTapUp: (_, _) {
                            if (keyboardOpenAtTouchDown) toggleKeyboard(true);
                          },
                          readOnly: !live,
                          theme: context.colors.terminal,
                          cursorType: TerminalCursorType.underline,
                          keyboardAppearance: context.colors.brightness,
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          textScaler: media.textScaler.clamp(
                            maxScaleFactor: 1.5,
                          ),
                          textStyle: TerminalStyle(
                            fontSize: fontSize,
                            fontFamily: monoFamily,
                          ),
                        ),
                      ),
                    ),
                    if (live &&
                        nativeKeyboard &&
                        keyboardVisible &&
                        !tuiVisible &&
                        herdrSession == null)
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.translucent,
                          excludeFromSemantics: true,
                          onTap: () => toggleKeyboard(true),
                        ),
                      ),
                    if ((herdrSession != null || tuiVisible) && live)
                      Positioned.fill(
                        child: HerdrScroll(
                          key: ValueKey((connection, herdrSession)),
                          keyboardOpen: keyboardVisible,
                          onTap: (position) =>
                              tapTerminal(position, keyboardVisible),
                          onStart: () => scrollRemainder = 0,
                          onScroll: scrollHerdr,
                        ),
                      ),
                    if (live)
                      Positioned.fill(
                        child: Builder(
                          builder: (_) {
                            final render = view.currentState?.renderTerminal;
                            if (render == null) return const SizedBox.shrink();
                            if (!hasHeader) return const SizedBox.shrink();
                            // Herdr paints its mobile header in the first two terminal rows.
                            // The hit target shares its rows, including the printed title and switch.
                            return Align(
                              alignment: Alignment.topCenter,
                              child: SizedBox(
                                width: double.infinity,
                                height: 6 + 2 * render.lineHeight,
                                child: Semantics(
                                  button: true,
                                  label: 'Switch Herdr tabs',
                                  child: GestureDetector(
                                    key: const ValueKey(
                                      'herdr-terminal-switch',
                                    ),
                                    behavior: HitTestBehavior.opaque,
                                    onTap: browseFromTerminal,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    if (!wasConnected && !choosingSession)
                      Positioned.fill(
                        child: _PreSessionView(
                          phase: phase,
                          status: status,
                          address: ep.address,
                          hostKeyIssue: trustError != null,
                          onBack: back,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (live)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: KeyBar(
                  navigation: compactTabs ? navigation : null,
                  height: short ? 46 : 54,
                  ctrl: ctrl,
                  keyboardVisible: keyboardVisible,
                  specialKeys: keys.open,
                  onPaste: paste,
                  onImages: pasteImages,
                  onPickImages: () => pickImages(keyboardVisible),
                  onCtrl: toggleControl,
                  onKey: (key) {
                    resetKeyboard();
                    terminal.keyInput(key);
                  },
                  onSpecialKeys: () => toggleSpecialKeys(keyboardVisible),
                  onToggleKeyboard: () => toggleKeyboard(keyboardVisible),
                ),
              )
            else if (wasConnected)
              _EndedBar(
                status: status,
                failed: failed,
                onBack: back,
                onReconnect: connection == null ? start : null,
              ),
            if (specialKeys)
              SizedBox(
                height: keys.room(media.size, inset),
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: keys.keyboardHeight(media.size),
                    maxHeight: keys.keyboardHeight(media.size),
                    child: SpecialKeysPanel(
                      bottomPadding: media.viewPadding.bottom,
                      onKey: (key) {
                        resetKeyboard();
                        sendSpecialKey(terminal, key);
                      },
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
