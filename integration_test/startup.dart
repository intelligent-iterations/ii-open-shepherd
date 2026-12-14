part of 'shell_test.dart';

void startupTests() {
  testWidgets(
    'Open Herdr on a verified saved login at startup and opt out',
    (t) async {
      final prefs = await SharedPreferences.getInstance();
      const login = SavedLogin(endpoint, pin, false);
      await login.save(password, null);
      addTearDown(() async {
        await login.forget();
        await prefs.remove(endpoint.autoHerdrKey);
      });
      await prefs.setString('host', endpoint.host);
      await prefs.setInt('port', endpoint.port);
      await prefs.setString('user', endpoint.user);
      await prefs.setString(endpoint.pinKey, pin);
      await prefs.setBool(endpoint.pluginKey, true);
      await prefs.remove(endpoint.autoHerdrKey);
      await prefs.setBool('tui.${endpoint.pluginKey}', false);
      final toggle = find.text('Open Herdr at startup');
      Future<void> launch() async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
        await prefs.reload();
        await t.pumpWidget(const RelayApp());
      }

      Future<void> change(bool enabled) async {
        await until(
          t,
          () => find.text(login.label).evaluate().isNotEmpty,
          'saved login restored',
        );
        await openAdvanced(t);
        await t.ensureVisible(toggle);
        await t.pumpAndSettle();
        await t.tap(toggle);
        await t.pumpAndSettle();
        await prefs.reload();
        expect(prefs.getBool(endpoint.autoHerdrKey), enabled);
      }

      await launch();
      await change(true);
      await t.ensureVisible(find.text(login.label));
      await t.pumpAndSettle();
      await t.tap(find.text(login.label));
      await until(
        t,
        () =>
            find.byType(TerminalView).evaluate().isNotEmpty &&
            t
                .widget<TerminalView>(find.byType(TerminalView))
                .terminal
                .buffer
                .getText()
                .contains(r'relaysim$'),
        'a saved plain SSH login opens a shell even with startup enabled',
      );
      expect(
        t
            .widget<TerminalView>(find.byType(TerminalView))
            .terminal
            .isUsingAltBuffer,
        isFalse,
      );
      await t.tap(find.byTooltip('Close session'));
      await t.pumpAndSettle();
      await launch();
      await until(
        t,
        () =>
            find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty &&
            t
                .widget<TerminalView>(find.byType(TerminalView))
                .terminal
                .isUsingAltBuffer,
        'automatic verified SSH session attached to Herdr',
      );
      await t.tap(find.byTooltip('Close session'));
      await t.pumpAndSettle();
      await change(false);
      await launch();
      await until(
        t,
        () => find.text(login.label).evaluate().isNotEmpty,
        'opt-out retained after restart',
      );
      await t.pumpAndSettle();
      expect(find.byType(ShellPage), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );
}
