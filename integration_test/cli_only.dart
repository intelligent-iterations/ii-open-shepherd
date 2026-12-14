part of 'shell_test.dart';

/// The disposable SSH fixture rejects the Python bind request for cli-*
/// sessions. No watcher or helper may supply these tabs or notifications.
void cliOnlyTests() {
  testWidgets(
    'Plain SSH without Python checks Herdr and delivers one notification',
    (t) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(endpoint.pinKey, pin);
      await prefs.setBool(endpoint.pluginKey, false);
      final ssh = ShellConnection();
      await t.pumpWidget(
        MaterialApp(
          theme: buildRelayTheme(),
          home: ShellPage(
            endpoint: endpoint,
            secret: password,
            keyText: null,
            prefs: prefs,
            createConnection: () => ssh,
          ),
        ),
      );
      final session = 'cli-${DateTime.now().millisecondsSinceEpoch}';
      await launchHerdrFromShell(t, command: 'herdr --session $session');
      final terminal = t
          .widget<TerminalView>(find.byType(TerminalView))
          .terminal;
      await until(
        t,
        () => find.byTooltip('Local alerts').evaluate().isNotEmpty,
        'no automatic fallback when the host lacks the helper',
      );
      await t.tap(find.byTooltip('Local alerts'));
      await t.pumpAndSettle();
      await t.tap(find.text('Completion only'));
      await t.pumpAndSettle();
      await until(
        t,
        () => find.byTooltip('Local alerts on').evaluate().isNotEmpty,
        'direct completion baseline',
      );
      expect(ssh.supportsHerdr, isFalse);
      expect(prefs.getBool(endpoint.pluginKey), isTrue);
      final ios = FlutterLocalNotificationsPlugin();
      Future<int> count() async => (await ios.getActiveNotifications())
          .where(
            (v) =>
                v.title == 'Herdr · $session' &&
                (v.body?.startsWith('Pane w1:p1 · Turn ') ?? false),
          )
          .length;
      expect(await count(), 0);
      final stamp = await ssh.completionSnapshot(session);
      expect(jsonDecode(stamp)['panes'], isEmpty);
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await until(
        t,
        () => find.byTooltip('Close tab list').evaluate().isNotEmpty,
        'Flutter tab list with CLI data',
      );
      await t.tap(find.byTooltip('Close tab list'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Local alerts on'));
      await until(t, () => find.text('Off').evaluate().isNotEmpty, 'bell menu');
      await t.pumpAndSettle();
      final watch = find.text('Watch for 15 minutes');
      if (watch.evaluate().isNotEmpty) {
        await t.tap(watch);
        await until(
          t,
          () => find.byType(SnackBar).evaluate().isNotEmpty,
          'iOS watch decision',
        );
        debugPrint(
          find.byTooltip('Background watch active').evaluate().isNotEmpty
              ? 'Background watch granted'
              : 'Background watch declined',
        );
      } else {
        debugPrint('Background watch unavailable');
        Navigator.pop(t.element(find.text('Off')));
      }
      await t.pumpAndSettle();
      const report =
          r'herdr pane report-agent "$HERDR_PANE_ID" --agent example --source test --state';
      terminal.textInput(
        ' $report working --seq 1 >/dev/null && sleep 2 && $report idle --seq 2 >/dev/null && printf "COMPLETE-%s" OK && sleep 30',
      );
      terminal.keyInput(TerminalKey.enter);
      await until(
        t,
        () => terminal.buffer.getText().contains('COMPLETE-OK'),
        'completion recorded by the test SSH account',
      );
      for (var i = 0; i < 30 && await count() == 0; i++) {
        await t.pump(const Duration(milliseconds: 500));
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      expect(await count(), 1);
      await t.pumpAndSettle();
      expect(find.byTooltip('Background watch active'), findsNothing);
      await Future<void>.delayed(const Duration(seconds: 11));
      await t.pump();
      expect(
        await count(),
        1,
        reason: 'no repeated alert for the same completion',
      );
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );
}
