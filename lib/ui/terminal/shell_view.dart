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
    final keyboardVisible = media.viewInsets.bottom > 0;
    final phase = this.phase;
    final fontSize = media.size.shortestSide >= 600
        ? 15.0
        : media.size.shortestSide < 360
        ? 12.0
        : 13.0;

    final session = herdrSession;
    final active = connection;
    final compactTabs = short && keyboardVisible;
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
            key: alertKey,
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
              if (keyboardVisible) toggleKeyboard(true);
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

    return Scaffold(
      backgroundColor: Obsidian.base,
      appBar: navigation != null && compactTabs
          ? null
          : AppBar(
              toolbarHeight: short || keyboardVisible ? 44 : 56,
              titleSpacing: 0,
              shape: const Border(
                bottom: BorderSide(color: Obsidian.highlightMed),
              ),
              leading: IconButton(
                onPressed: back,
                tooltip: 'Close session',
                icon: const Icon(Icons.close_rounded),
              ),
              backgroundColor: Obsidian.surface,
              foregroundColor: Obsidian.text,
              title:
                  navigation ??
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: keyboardVisible ? () => toggleKeyboard(true) : null,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: _SessionTitle(
                        name: selectedSession == null
                            ? '${ep.user}@${ep.host}'
                            : '$selectedSession · ${ep.host}',
                        phase: phase,
                        status: choosingSession ? "Choose a session" : status,
                        compact: short || keyboardVisible,
                      ),
                    ),
                  ),
              actions: [?alerts, const SizedBox(width: 4)],
            ),
      body: SafeArea(
        child: Column(
          children: [
            // Keep the same subscription alive when landscape hides the app bar.
            if (compactTabs && alerts != null) Offstage(child: alerts),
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
                          theme: shepherdTerminal,
                          cursorType: TerminalCursorType.underline,
                          keyboardAppearance: Brightness.dark,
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
                          dismissKeyboard: () => toggleKeyboard(true),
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
                child: _KeyBar(
                  navigation: compactTabs ? navigation : null,
                  height: short ? 46 : 54,
                  ctrl: ctrl,
                  keyboardVisible: keyboardVisible,
                  onPaste: paste,
                  onCtrl: toggleControl,
                  onKey: (key) {
                    resetKeyboard();
                    terminal.keyInput(key);
                  },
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
          ],
        ),
      ),
    );
  }
}
