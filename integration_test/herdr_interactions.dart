part of 'shell_test.dart';

void herdrInteractionTests(IntegrationTestWidgetsFlutterBinding binding) {
  testWidgets(
    'Phone tab picker switches the actual named session and keeps workspaces distinct',
    (t) async {
      final connection = _TabFixtureConnection();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(endpoint.pinKey, pin);
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildRelayTheme(),
          home: ShellPage(
            herdr: false,
            endpoint: endpoint,
            secret: password,
            keyText: null,
            prefs: prefs,
            createConnection: () => connection,
          ),
        ),
      );
      await prefs.setBool(endpoint.pluginKey, false);
      await launchHerdrFromShell(
        t,
        command: 'herdr --session nav-${DateTime.now().millisecondsSinceEpoch}',
      );
      final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
      await until(
        t,
        () =>
            term.isUsingAltBuffer &&
            find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty,
        'mobile Herdr controls attached',
      );
      expect(prefs.getBool(endpoint.pluginKey), isTrue);
      if (term.buffer.getText().contains('esc close')) {
        term.keyInput(TerminalKey.escape);
      }
      await until(
        t,
        () => term.buffer.getText().contains(r'relaysim$'),
        'fixture shell ready',
      );
      term.textInput(
        r""" herdr tab rename "$(herdr api snapshot | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["snapshot"]["focused_tab_id"])')" Editor >/dev/null && herdr tab create --label Logs --cwd /tmp --no-focus >/dev/null && herdr workspace create --label Deploy --cwd /tmp --no-focus >/dev/null && printf 'TABS-%s' READY""",
      );
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => term.buffer.getText().contains('TABS-READY'),
        'real tabs are ready',
      );
      // Tap the printed switch at the right edge of Herdr, as on the phone.
      final switchArea = find.byKey(const ValueKey('herdr-terminal-switch'));
      await until(
        t,
        () => switchArea.evaluate().isNotEmpty,
        'rendered switch is tappable',
      );
      final area = t.getRect(switchArea);
      await t.tapAt(Offset(area.right - 24, area.center.dy));
      await until(
        t,
        () => find.text('Deploy').evaluate().isNotEmpty,
        'picker grouped by workspace',
      );
      await t.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Editor'), findsNothing);
      final workspace = t
          .state<HerdrNavigationState>(find.byType(HerdrNavigation))
          .layout!
          .current!
          .workspaceId;
      await t.tap(find.byKey(ValueKey(workspace)));
      await t.pumpAndSettle();
      expect(find.widgetWithText(ListTile, 'Editor'), findsOneWidget);
      if (const bool.fromEnvironment('SSH_VISUAL_QA')) {
        // Let iOS present the sheet before XCTest captures the native window.
        for (var frame = 0; frame < 12; frame++) {
          await t.pump(const Duration(milliseconds: 50));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
        await binding.takeScreenshot('Herdr phone tab picker');
      }
      await t.ensureVisible(find.widgetWithText(ListTile, 'Logs'));
      await t.tap(find.widgetWithText(ListTile, 'Logs'));
      await until(
        t,
        () =>
            find.text('Logs').evaluate().length == 1 &&
            find.byType(ListTile).evaluate().isEmpty,
        'Logs active',
      );
      term.textInput(
        r""" case "$PWD" in */tmp) printf 'RIGHT-%s' PANE;; esac""",
      );
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => term.buffer.getText().contains('RIGHT-PANE'),
        'input went to the selected remote tab',
      );
      await t.tap(find.byTooltip('Previous Herdr tab'));
      await until(
        t,
        () =>
            find.text('Editor').evaluate().isNotEmpty &&
            term.buffer.getText().contains('TABS-READY'),
        'one tap returned to the original terminal history',
      );
      await t.tap(find.byTooltip('Next Herdr tab'));
      await until(
        t,
        () =>
            find.text('Logs').evaluate().isNotEmpty &&
            term.buffer.getText().contains('RIGHT-PANE'),
        'next goes to the adjacent tab',
      );
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await until(
        t,
        () => find.text('Deploy').evaluate().isNotEmpty,
        'cross-workspace picker opened',
      );
      await t.pumpAndSettle();
      await t.tap(find.widgetWithText(ListTile, 'Deploy'));
      await t.pumpAndSettle();
      expect(find.text('Logs'), findsOneWidget);
      final deployTab = find.widgetWithText(ListTile, 'tmp');
      await t.ensureVisible(deployTab);
      await t.tap(deployTab);
      await until(
        t,
        () => find.textContaining('Deploy ·').evaluate().isNotEmpty,
        'selected tab belongs to the other workspace',
      );
      await checkAgentSwitcher(t, term);
      connection.failList = true;
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await until(
        t,
        () => find.text('Try again').evaluate().isNotEmpty,
        'failed metadata stays in the Flutter picker',
      );
      expect(find.text('Use terminal switcher'), findsNothing);
      connection.failList = false;
      await t.tap(find.text('Try again'));
      await until(
        t,
        () => find.byTooltip('Close tab list').evaluate().isNotEmpty,
        'retry loaded Flutter metadata',
      );
      await t.tap(find.byTooltip('Close tab list'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
  );

  testWidgets('Herdr keyboard gestures and recovery after transport loss', (
    t,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final transport = <ShellConnection>[];
    await t.pumpWidget(
      MaterialApp(
        home: ShellPage(
          herdr: true,
          endpoint: endpoint,
          secret: password,
          keyText: null,
          prefs: prefs,
          createConnection: () {
            final c = ShellConnection();
            transport.add(c);
            return c;
          },
        ),
      ),
    );
    await launchHerdrFromShell(
      t,
      command:
          'herdr --session phone-qa-${DateTime.now().millisecondsSinceEpoch}',
    );
    final finder = find.byType(TerminalView);
    TerminalView terminalView() => t.widget<TerminalView>(finder);
    await until(
      t,
      () =>
          find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty &&
          terminalView().terminal.isUsingAltBuffer,
      'persistent Herdr attached',
    );
    expect(terminalView().keyboardType, TextInputType.text);
    await t.tap(find.byIcon(Icons.keyboard_rounded));
    await until(
      t,
      () => find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty,
      'software keyboard visible',
    );
    final term = terminalView().terminal;
    // Dismiss Herdr's first-run settings before typing into its active shell.
    if (term.buffer.getText().contains('esc close')) {
      term.keyInput(TerminalKey.escape);
      await until(
        t,
        () => !term.buffer.getText().contains('esc close'),
        'settings dismissed',
      );
    }
    await until(
      t,
      () => term.buffer.getText().contains('relaysim\$'),
      'active shell pane is visible',
    );
    term.textInput('\x03');
    const native = MethodChannel('relay/tests/paste');
    expect(
      await native.invokeMethod<String>('keyboard', 'dictate'),
      contains('draft'),
    );
    expect(
      await native.invokeMethod<String>('keyboard', 'revise'),
      contains('revised'),
    );
    await until(
      t,
      () => term.buffer.getText().contains('revised'),
      'native keyboard revision reached the prompt',
    );
    expect(term.buffer.getText(), isNot(contains('VOICE-revised')));
    expect(await native.invokeMethod<String>('keyboard', 'return'), 'returned');
    await until(
      t,
      () => term.buffer.getText().contains('VOICE-revised'),
      'the shell ran the final dictated phrase',
    );
    final marker =
        'q${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    final historyCommand =
        ' m=$marker; for i in {1..100}; do echo \$m-\$i; done';
    await pasteFromSystemControl(t, historyCommand);
    await until(
      t,
      () => term.buffer.getText().contains(marker),
      'system paste reached Herdr with the native keyboard open',
    );
    term.keyInput(TerminalKey.enter);
    await until(
      t,
      () => term.buffer.getText().contains('$marker-100'),
      'test pane has chat history',
    );
    int oldestVisible() => RegExp('$marker-([0-9]+)')
        .allMatches(term.buffer.getText())
        .map((m) => int.parse(m[1]!))
        .fold(101, (old, v) => v < old ? v : old);
    final oldest = oldestVisible();
    final sent = <String>[];
    final output = term.onOutput!;
    term.onOutput = (data) {
      sent.add(data);
      output(data);
    };
    await t.drag(finder, const Offset(0, 82));
    await t.pump();
    expect(
      sent.any(
        (event) => event.startsWith('\x1b[<64;') || event.startsWith('\x1b[M'),
      ),
      isTrue,
      reason: 'swiping up the history sends a wheel event to the Herdr pane',
    );
    await until(
      t,
      () => oldestVisible() < oldest,
      'older lines appeared inside the remote pane',
    );
    expect(find.byIcon(Icons.keyboard_hide_rounded), findsOneWidget);
    await t.tapAt(t.getCenter(finder));
    await until(
      t,
      () => find.byIcon(Icons.keyboard_rounded).evaluate().isNotEmpty,
      'tap outside keyboard dismisses it',
    );
    await checkPaneTapKeepsKeyboardClosed(t);
    // Clear the old viewport, then check a flick without the software keyboard.
    await t.fling(finder, const Offset(0, -120), 900);
    await t.pumpAndSettle();
    await until(
      t,
      () => term.buffer.getText().contains('$marker-100'),
      'back at live output',
    );
    sent.clear();
    await t.fling(finder, const Offset(0, 76), 950);
    final atRelease = sent.length;
    await t.pump(const Duration(milliseconds: 90));
    await t.pump(const Duration(milliseconds: 90));
    expect(
      sent.length,
      greaterThan(atRelease),
      reason: 'flick continues after lift',
    );
    await until(
      t,
      () => oldestVisible() < oldest,
      'keyboard-closed flick scrolls the remote pane',
    );
    await t.pumpAndSettle();
    transport.single.close();
    await until(
      t,
      () =>
          transport.length == 2 &&
          find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty,
      'automatically reconnects to Herdr after transport closes',
    );
    await until(
      t,
      () =>
          terminalView().terminal.isUsingAltBuffer &&
          terminalView().terminal.buffer.getText().contains('relaysim\$'),
      'the remote pane is redrawn after reconnect',
    );
    try {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
      ]);
      await until(
        t,
        () => term.viewWidth > 64 && term.buffer.getText().contains('switch'),
        'wide iPhone keeps the Herdr mobile switcher',
      );
      final bell = find.byType(AlertButton, skipOffstage: false);
      final alertState = t.state(bell);
      final toolbar = t.element(find.byType(AppBar));
      await t.tap(find.byIcon(Icons.keyboard_rounded));
      await until(
        t,
        () =>
            find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty &&
            find.byType(AppBar).evaluate().isEmpty,
        'landscape keyboard leaves room for the chat',
      );
      expect(term.viewHeight, greaterThan(2));
      expect(find.byType(AlertButton), findsNothing);
      expect(
        t.element(find.byType(AppBar, skipOffstage: false)),
        same(toolbar),
      );
      expect(t.state(bell), same(alertState));
      expect(find.byTooltip('Browse Herdr tabs'), findsOneWidget);
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await until(
        t,
        () => find.byTooltip('Close tab list').evaluate().isNotEmpty,
        'landscape picker opened above keyboard',
      );
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Close tab list'));
      await t.pumpAndSettle();
      if (find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty) {
        await t.tap(find.byIcon(Icons.keyboard_hide_rounded));
      }
      await until(
        t,
        () => find.byType(AlertButton).evaluate().isNotEmpty,
        'alert bell returns when the keyboard closes',
      );
      expect(t.state(bell), same(alertState));
    } finally {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
      ]);
    }
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
