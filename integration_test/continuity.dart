part of 'shell_test.dart';

/// Two ordinary SSH shells bracket the mobile login. Shell variables cannot
/// survive a replacement process, so this tests continuity beyond screen text.
void continuityTests() {
  testWidgets(
    'Another SSH client and the phone share a persistent Herdr TUI shell',
    (t) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.clear();
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      await t.tap(find.text('Find nearby'));
      await until(
        t,
        () => find.text('Enter address manually').evaluate().isNotEmpty,
        'first launch offers manual SSH',
      );
      await t.pumpAndSettle();
      final manual = find.text('Enter address manually');
      await t.ensureVisible(manual);
      await t.tap(manual);
      await t.pumpAndSettle();
      expect(find.text('Find nearby'), findsOneWidget);
      expect(find.text('Find nearby servers'), findsNothing);
      expect(prefs.getBool('discoveryIntroSeen'), isTrue);
      await t.pumpWidget(const SizedBox.shrink());
      await prefs.setString(endpoint.pinKey, pin);
      final name = 'studio-${DateTime.now().millisecondsSinceEpoch}';
      Future<ShellConnection> ordinaryClient(
        String command,
        String expected,
      ) async {
        final connection = ShellConnection();
        addTearDown(connection.close);
        final channel = await connection.open(
          endpoint: endpoint,
          secret: password,
          keyText: null,
          verify: (_, bytes) => utf8.decode(bytes) == pin,
          columns: 80,
          rows: 24,
        );
        final output = StringBuffer();
        channel.stdout
            .cast<List<int>>()
            .transform(utf8.decoder)
            .listen(output.write, onError: (_) {});
        unawaited(channel.stderr.drain<void>().catchError((Object _) {}));
        bool contains(String value) => output.toString().contains(value);
        void run(String text) => channel.write(utf8.encode('$text\r'));
        await until(t, () => contains(r'relaysim$'), 'ordinary shell');
        output.clear();
        run('herdr --session $name');
        await until(t, () => contains(r'relaysim$'), 'desktop attached');
        run(command);
        await until(
          t,
          () => contains(expected),
          'cross-client value $expected',
        );
        return connection;
      }

      final desktop = await ordinaryClient(
        'export FROM_DESKTOP=desk42 && echo DESK-\$FROM_DESKTOP',
        'DESK-desk42',
      );
      desktop.close();
      await t.pumpWidget(const RelayApp());
      await until(
        t,
        () => find.text('SSH address').evaluate().isNotEmpty,
        'home',
      );
      await t.pumpAndSettle();
      await enterPassword(t);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await openAdvanced(t);
      expect(
        t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
        isTrue,
      );
      final mobile = find.text('Mobile UI');
      await t.ensureVisible(mobile);
      await t.pumpAndSettle();
      await t.tap(mobile);
      await t.pumpAndSettle();
      await t.tap(find.text('Use native TUI'));
      await t.pumpAndSettle();
      final open = find.text('Open Herdr');
      await t.ensureVisible(open);
      await t.pumpAndSettle();
      await t.tap(open);
      await until(
        t,
        () => find.text('Herdr sessions').evaluate().isNotEmpty,
        'SSH session picker',
      );
      await t.pumpAndSettle().timeout(const Duration(seconds: 6));
      final filter = find.widgetWithText(TextField, 'Find a session');
      if (filter.evaluate().isNotEmpty) {
        await t.enterText(filter, name);
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
      }
      final sessionRow = find.widgetWithText(ListTile, name);
      expect(
        sessionRow,
        findsOneWidget,
        reason: 'running TUI session listed by SSH',
      );
      await t.ensureVisible(sessionRow);
      await t.pumpAndSettle();
      await t.tap(sessionRow);
      final view = find.byType(TerminalView);
      await until(
        t,
        () =>
            view.evaluate().isNotEmpty &&
            t.widget<TerminalView>(view).terminal.isUsingAltBuffer,
        'TUI attached',
      );
      final terminal = t.widget<TerminalView>(view).terminal;
      await until(
        t,
        () => terminal.buffer.getText().contains(r'relaysim$'),
        'original shell',
      );
      terminal.textInput(
        'export FROM_PHONE=phone73 && echo MOBILE-\$FROM_DESKTOP',
      );
      terminal.keyInput(TerminalKey.enter);
      await until(
        t,
        () => terminal.buffer.getText().contains('MOBILE-desk42'),
        'phone saw desktop environment',
      );
      expect(find.byType(HerdrNavigation), findsNothing);
      await t.tap(find.byTooltip('Close session'));
      await t.pumpAndSettle();
      final laptop = await ordinaryClient(
        'echo BACK-\$FROM_PHONE',
        'BACK-phone73',
      );
      laptop.close();
      expect(prefs.getBool(endpoint.pluginKey), isFalse);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );
}
