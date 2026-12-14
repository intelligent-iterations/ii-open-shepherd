part of 'shell_test.dart';

void savedLoginTests(IntegrationTestWidgetsFlutterBinding binding) {
  testWidgets(
    'Save only verified SSH logins, reconnect, replace and forget',
    (t) async {
      final prefs = await SharedPreferences.getInstance();
      final login = SavedLogin(endpoint, pin, false);
      final card = find.text(login.label);
      final fields = find.byType(TextFormField);

      Future<void> tap(Finder control) async {
        await t.ensureVisible(control);
        await t.pumpAndSettle();
        await t.tap(control.hitTestable());
        await t.pumpAndSettle();
      }

      Future<void> freshForm() async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpAndSettle();
        await prefs.reload();
        await t.pumpWidget(const RelayApp());
        await until(
          t,
          () => card.evaluate().isNotEmpty,
          'saved login restored',
        );
        expect(fields, findsOneWidget);
        expect(find.text('Password'), findsNothing);
      }

      Future<void> connected() async {
        await until(
          t,
          () => find.text('Connected').evaluate().isNotEmpty,
          'SSH signed in',
        );
        final terminal = t
            .widget<TerminalView>(find.byType(TerminalView))
            .terminal;
        terminal.textInput("printf 'VAULT-%s' VERIFIED");
        terminal.keyInput(TerminalKey.enter);
        await until(
          t,
          () => terminal.buffer.getText().contains('VAULT-VERIFIED'),
          'remote shell output',
        );
        await tap(find.byTooltip('Close session'));
      }

      Future<void> enterSecret(String value) async {
        await t.ensureVisible(fields.last);
        await t.enterText(fields.last, value);
        FocusManager.instance.primaryFocus?.unfocus();
        await t.pumpAndSettle();
        await tap(find.text('Open SSH shell'));
      }

      // The preceding first-use scenario created the password login.
      await freshForm();
      await tap(card);
      await connected();
      await freshForm();
      await enterServer(t);
      await enterSecret('not-the-password');
      await until(
        t,
        () => find.textContaining('Sign-in failed').evaluate().isNotEmpty,
        'rejected credentials',
      );
      await tap(find.byTooltip('Close session'));
      await freshForm();
      await tap(card);
      await connected();

      // Only the system document selection is simulated. The encrypted key,
      // Keychain, local files, SSH authentication and terminal are real.
      final key = utf8.decode(
        base64Decode(const String.fromEnvironment('SSH_TEST_KEY_B64')),
      );
      const picker = MethodChannel('relay/keyPicker');
      binding.defaultBinaryMessenger.setMockMethodCallHandler(
        picker,
        (call) async => {'name': 'test-key', 'text': key},
      );
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          picker,
          null,
        ),
      );
      await freshForm();
      await enterServer(t);
      await tap(find.text('Private key'));
      await tap(find.text('Choose key from Files'));
      await enterSecret('fixture-key');
      await connected();
      final profiles = (await SavedLogin.list()).where(
        (e) => e.matches(endpoint, pin),
      );
      expect(profiles.single.usesKey, isTrue);
      await freshForm();
      await tap(card);
      await connected();

      const bridge = MethodChannel('relay/tests/paste');
      final checks = await bridge.invokeMapMethod<String, Object>('storage');
      expect(checks, isNotEmpty);
      expect(
        checks!.values.every((value) => value == true),
        isTrue,
        reason: checks.toString(),
      );
      expect(
        prefs.getKeys().any(
          (k) => k.contains('password') || k.contains('privateKey'),
        ),
        isFalse,
      );

      await freshForm();
      await tap(find.byTooltip('Forget ${login.label}'));
      await tap(find.text('Forget'));
      await until(t, () => card.evaluate().isEmpty, 'saved credential removed');
      expect(
        (await SavedLogin.list()).any((e) => e.matches(endpoint, pin)),
        isFalse,
      );
      expect(prefs.getString(endpoint.pinKey), pin);
      expect(prefs.getString('host'), isNull);

      await enterServer(t);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await tap(find.text('Save on this device'));
      await enterSecret(password);
      await connected();
      expect(
        (await SavedLogin.list()).any((e) => e.matches(endpoint, pin)),
        isFalse,
      );
      expect(prefs.getString('host'), isNull);
    },
    semanticsEnabled: false,
  );
}

/// Run after the banner scenario in a separate launch of the same install.
void savedLoginRelaunch() {
  testWidgets(
    'One tap opens the SSH login saved by the prior app process',
    (t) async {
      await t.pumpWidget(const RelayApp());
      final card = find.text(SavedLogin(endpoint, pin, false).label);
      await until(
        t,
        () => card.evaluate().isNotEmpty,
        'previously saved login',
      );
      await t.ensureVisible(card);
      await t.pumpAndSettle();
      await t.tap(card);
      await until(
        t,
        () => find.text('Connected').evaluate().isNotEmpty,
        'saved login authenticated',
      );
      final terminal = t
          .widget<TerminalView>(find.byType(TerminalView))
          .terminal;
      terminal.textInput("printf 'AFTER-%s' RELAUNCH");
      terminal.keyInput(TerminalKey.enter);
      await until(
        t,
        () => terminal.buffer.getText().contains('AFTER-RELAUNCH'),
        'interactive terminal after relaunch',
      );
      await t.tap(find.byTooltip('Close session'));
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );
}
