import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/demo_alerts.dart';
import 'package:ii_open_shepherd/data/notifications/local_alerts.dart';
import 'package:ii_open_shepherd/data/notifications/notification_links.dart';
import 'package:ii_open_shepherd/data/ssh/connection_failure.dart';
import 'package:ii_open_shepherd/data/ssh/shell_connection.dart';
import 'package:ii_open_shepherd/data/ssh/terminal_text.dart';
import 'package:ii_open_shepherd/data/storage/device_storage.dart';
import 'package:ii_open_shepherd/domain/demo_session.dart';
import 'package:ii_open_shepherd/domain/endpoint.dart';
import 'package:ii_open_shepherd/domain/terminal_alert_source.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:ii_open_shepherd/ui/core/theme.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';
import 'package:ii_open_shepherd/ui/notifications/alert_button.dart';
import 'package:ii_open_shepherd/ui/terminal/shell_page.dart';
import 'package:ii_open_shepherd/ui/terminal/special_keys.dart';
import 'package:ii_open_shepherd/ui/terminal/terminal_keyboard.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:xterm/xterm.dart';

part 'agent_switcher.dart';
part 'cli_only.dart';
part 'continuity.dart';
part 'herdr_interactions.dart';
part 'local_alerts.dart';
part 'mobile_controls.dart';
part 'pane_taps.dart';
part 'recovery.dart';
part 'saved_logins.dart';
part 'special_keys.dart';
part 'startup.dart';

const endpoint = Endpoint('127.0.0.1', 22991, 'relaysim');
const password = String.fromEnvironment('SSH_TEST_PASSWORD');
const pin = String.fromEnvironment('SSH_TEST_PIN');

Future<void> enterServer(WidgetTester t) async {
  final field = find.byType(TextFormField);
  await t.ensureVisible(field);
  await t.enterText(field, '${endpoint.user}@${endpoint.address}');
  final next = find.byTooltip('Continue');
  await t.ensureVisible(next);
  await t.pumpAndSettle();
  await t.tap(next);
  await t.pumpAndSettle();
  expect(find.text(endpoint.address), findsOneWidget);
  expect(t.widget<TextFormField>(field.first).controller!.text, endpoint.user);
}

Future<void> enterPassword(WidgetTester t) async {
  await enterServer(t);
  final secret = find.byType(TextFormField).last;
  await t.ensureVisible(secret);
  await t.enterText(secret, password);
}

Future<void> openAdvanced(WidgetTester t) async {
  if (find.text('Mobile UI').evaluate().isNotEmpty) return;
  final button = find.text('Advanced');
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

Future<void> until(
  WidgetTester tester,
  bool Function() ready,
  String reason, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final end = DateTime.now().add(timeout);
  while (!ready() && DateTime.now().isBefore(end)) {
    await tester.pump(const Duration(milliseconds: 150));
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  expect(ready(), isTrue, reason: reason);
}

Future<void> pasteFromSystemControl(WidgetTester t, String text) async {
  final control = find.byType(UiKitView);
  await until(
    t,
    () => control.evaluate().length == 1,
    'one visible iOS paste button',
  );
  await t.ensureVisible(control);
  const bridge = MethodChannel('relay/tests/paste');
  final end = DateTime.now().add(const Duration(seconds: 8));
  String? status;
  do {
    await t.pump(const Duration(milliseconds: 150));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    status = await bridge.invokeMethod<String>('paste', text);
    if (status == 'delivered') return;
  } while (DateTime.now().isBefore(end));
  fail('Native system paste failed: $status');
}

/// Pastes a generated PNG through the iOS control and returns its size.
Future<int> pasteImageFromSystemControl(WidgetTester t) async {
  await t.ensureVisible(find.byType(UiKitView));
  const bridge = MethodChannel('relay/tests/paste');
  final end = DateTime.now().add(const Duration(seconds: 8));
  String? reply;
  do {
    await t.pump(const Duration(milliseconds: 150));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    reply = await bridge.invokeMethod<String>('pasteImage');
    final size = RegExp(r'^delivered (\d+)$').firstMatch(reply ?? '');
    if (size != null) return int.parse(size[1]!);
  } while (DateTime.now().isBefore(end));
  fail('Native image paste failed: $reply');
}

/// A fading status message still takes taps meant for the key bar below it.
bool statusClosed() => find.byType(SnackBar).evaluate().isEmpty;

/// Taps the photo key, then chooses a generated photo in the iOS picker.
Future<void> pickPhotoFromLibrary(WidgetTester t) async {
  await t.tap(find.byIcon(Icons.add_photo_alternate_rounded));
  const bridge = MethodChannel('relay/tests/paste');
  final end = DateTime.now().add(const Duration(seconds: 8));
  String? reply;
  do {
    await t.pump(const Duration(milliseconds: 150));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    reply = await bridge.invokeMethod<String>('pickPhoto');
    if (reply == 'delivered') return;
    // Only an opening picker is worth waiting for.
  } while (reply == 'photo picker is not open' && DateTime.now().isBefore(end));
  fail('Photo picker failed: $reply');
}

Future<void> launchHerdrFromShell(
  WidgetTester t, {
  String command = 'herdr',
}) async {
  final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
  await until(
    t,
    () =>
        !term.isUsingAltBuffer && term.buffer.getText().contains('relaysim\$'),
    'SSH opens at the regular shell prompt',
  );
  term.textInput(command);
  term.keyInput(TerminalKey.enter);
}

class _TabFixtureConnection extends ShellConnection {
  bool failList = false;
  @override
  Future<String> herdrTabs(
    String terminalId,
    String session, [
    String? target,
  ]) {
    if (failList) throw const ConnectionFailure('Unavailable for this test');
    return super.herdrTabs(terminalId, session, target);
  }
}

Future<void> checkPaneTapKeepsKeyboardClosed(WidgetTester tester) async {
  final pane = find.byType(TerminalView);
  await tester.tapAt(tester.getCenter(pane));
  await tester.pump(const Duration(milliseconds: 150));
  await tester.tapAt(tester.getCenter(pane));
  await Future<void>.delayed(const Duration(milliseconds: 550));
  await tester.pumpAndSettle();
  expect(find.byIcon(Icons.keyboard_rounded), findsOneWidget);
  const bridge = MethodChannel('relay/tests/paste');
  expect(
    await bridge.invokeMethod<String>('keyboard', 'status'),
    'no keyboard responder',
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final legacy = SharedPreferencesStorePlatform.instance;
  DevicePreferences.install();
  setUp(() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key
        in prefs
            .getKeys()
            .where((k) => k.startsWith('herdr.resume.'))
            .toList()) {
      await prefs.remove(key);
    }
  });
  setUpAll(() async {
    if (const bool.fromEnvironment('SSH_MIGRATION_QA')) {
      // Only on a fresh, disposable simulator. Exercise the previous storage backend.
      const marker = 'migration.example';
      await legacy.setValue('String', 'flutter.host', marker);
      await legacy.setValue('Int', 'flutter.port', 2222);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('host'), marker);
      expect(prefs.getInt('port'), 2222);
      expect((await legacy.getAll()).containsKey('flutter.host'), isFalse);
      await prefs.reload();
      expect(prefs.getString('host'), marker);
      debugPrint('Previous endpoint migrated and removed from defaults');
    }
    // XCTest enables native accessibility just after the first iOS frame.
    // Let that platform-owned semantics handle settle before widget leak checks.
    runApp(const RelayApp());
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (!binding.platformDispatcher.semanticsEnabled &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });

  if (const bool.fromEnvironment('SSH_SWITCHER_QA')) {
    continuityTests();
    herdrInteractionTests(binding);
    mobileControlTests();
    paneTapTests();
    specialKeyTests();
    herdrPrefixTests();
    startupTests();
    if (const bool.fromEnvironment('SSH_ALERTS_QA')) localAlertTests();
    if (const bool.fromEnvironment('SSH_CLI_QA')) cliOnlyTests();
    return;
  }
  if (const bool.fromEnvironment('SSH_CONTROLS_ONLY')) {
    mobileControlTests();
    return;
  }
  if (const bool.fromEnvironment('SSH_TAPS_ONLY')) {
    paneTapTests();
    return;
  }
  if (const bool.fromEnvironment('SSH_KEYS_ONLY')) {
    specialKeyTests();
    herdrPrefixTests();
    return;
  }
  if (const bool.fromEnvironment('SSH_REOPEN_QA')) savedLoginRelaunch();
  if (const bool.fromEnvironment('SSH_ALERTS_QA')) {
    localAlertTests();
    if (const bool.fromEnvironment('SSH_ALERTS_ONLY')) return;
  }

  testWidgets(
    'First-use trust, password login, interactive PTY, Ctrl-C and clean exit',
    (t) async {
      expect(password, isNotEmpty);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(endpoint.pinKey);
      await prefs.setBool(endpoint.pluginKey, false);
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      final fields = find.byType(TextFormField);
      if (const bool.fromEnvironment('SSH_DISCOVERY_QA')) {
        await openAdvanced(t);
        await pasteFromSystemControl(t, 'ssh://relaysim@127.0.0.1:22991');
        await until(
          t,
          () => find.text(endpoint.address).evaluate().isNotEmpty,
          'system paste populated SSH destination',
        );
        expect(
          t.widget<TextFormField>(fields.first).controller!.text,
          endpoint.user,
        );
        await t.tap(find.byTooltip('Change server'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Find nearby hosts'));
        await t.pumpAndSettle();
        final consent = find.text('Find nearby servers');
        if (consent.evaluate().isNotEmpty) {
          await t.ensureVisible(consent);
          await t.tap(consent);
        }
        await until(
          t,
          () => find.text('Relay QA SSH').evaluate().isNotEmpty,
          'real Bonjour SSH advertisement',
        );
        await t.ensureVisible(find.text('Relay QA SSH'));
        await t.tap(find.text('Relay QA SSH'));
        await t.pumpAndSettle();
        expect(find.textContaining('.local:22991'), findsOneWidget);
        await t.enterText(fields.first, endpoint.user);
        await t.enterText(fields.last, password);
      } else {
        await enterPassword(t);
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      final connect = find.text('Open SSH shell');
      await until(
        t,
        () => MediaQuery.viewInsetsOf(t.element(fields.first)).bottom == 0,
        'keyboard dismissed before connecting',
      );
      await Scrollable.ensureVisible(t.element(connect), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(connect.hitTestable());
      await until(
        t,
        () => find.text('Trust host').evaluate().isNotEmpty,
        'first-use host trust prompt',
      );
      expect(find.text(pin), findsOneWidget);
      await t.tap(find.text('Trust host'));
      await until(
        t,
        () => find.text('Connected').evaluate().isNotEmpty,
        'authenticated interactive shell',
      );
      expect(find.byTooltip('Local alerts'), findsNothing);
      expect(prefs.getBool(endpoint.pluginKey), isFalse);
      await checkPaneTapKeepsKeyboardClosed(t);
      await t.tap(find.byIcon(Icons.keyboard_rounded));
      await until(
        t,
        () => find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty,
        'keyboard button opens it in a plain shell',
      );
      await t.pumpAndSettle();
      await t.tapAt(t.getCenter(find.byType(TerminalView)));
      await until(
        t,
        () => find.byIcon(Icons.keyboard_rounded).evaluate().isNotEmpty,
        'pane tap closes it in a plain shell',
      );
      final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
      String screen() => term.buffer.getText();
      await until(
        t,
        () => screen().contains(r'relaysim$'),
        'interactive login prompt',
      );
      if (const bool.fromEnvironment('SSH_DISCOVERY_QA')) {
        await pasteFromSystemControl(t, "printf 'PASTE-%s' MOBILE");
        await until(
          t,
          () => screen().contains("PASTE-%s"),
          'native paste entered terminal',
        );
        term.keyInput(TerminalKey.enter);
        await until(
          t,
          () => screen().contains("PASTE-MOBILE"),
          'remote shell executed pasted text on Return',
        );
        await pasteFromSystemControl(t, "echo unwanted\necho second");
        await until(
          t,
          () => find.text('Paste control characters?').evaluate().isNotEmpty,
          'multiline paste asks before sending',
        );
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(screen(), isNot(contains('echo unwanted')));
      }
      // A copied image is saved on the host and its path typed at the prompt.
      term.textInput('ls -ln ');
      final size = await pasteImageFromSystemControl(t);
      final saved = RegExp(
        '^-rw-------@? .* $size .*/open-shepherd/images/[^/ ]+/image\\.png',
        multiLine: true,
      );
      await until(
        t,
        () => screen().contains('/image.png'),
        'pasted image path entered terminal',
      );
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => saved.hasMatch(screen()),
        'pasted image saved privately on the server',
      );
      await until(t, statusClosed, 'image status closed after paste');
      // A chosen photo is turned upright and sent without its metadata.
      term.textInput('f=');
      await pickPhotoFromLibrary(t);
      await until(
        t,
        () => screen().contains('/image.jpg'),
        'chosen photo path entered terminal',
      );
      term.textInput(
        '; sips -g pixelWidth -g pixelHeight "\$f"; printf "META-%s\\n" '
        '"\$(LC_ALL=C grep -c open-shepherd-metadata "\$f")"',
      );
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () =>
            RegExp(r'pixelWidth: 4\s+pixelHeight: 6').hasMatch(screen()) &&
            screen().contains('META-0'),
        'chosen photo saved upright without metadata',
      );
      await until(t, statusClosed, 'image status closed after photo');
      term.textInput("printf 'PTY-%s\\n' VERIFIED; stty size");
      await t.tap(find.byType(SpecialKeysIcon));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey(SpecialKey.enter)));
      await until(
        t,
        () =>
            screen().contains('PTY-VERIFIED') &&
            RegExp(r'\d+ \d+').hasMatch(screen()),
        'touch Return and PTY size',
      );
      term.textInput(r"printf '\033[35m\316\273\347\225\214\033[0m\n'");
      expect(term.keyInput(TerminalKey.enter), isTrue);
      await until(t, () => screen().contains('λ界'), 'UTF-8 and ANSI output');
      term.textInput('sleep 60');
      term.keyInput(TerminalKey.enter);
      await t.pump(const Duration(milliseconds: 300));
      await t.tap(find.text('Ctrl'));
      await t.pump();
      term.textInput('c');
      term.textInput("printf 'INT-%s\\n' OK");
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => screen().contains('INT-OK'),
        'interrupt running program',
      );
      expect(prefs.getString(endpoint.pinKey), pin);
      term.textInput('exit 7');
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () =>
            find.text('Shell exited · 7').evaluate().isNotEmpty &&
            find.text('Ctrl').evaluate().isEmpty,
        'shell exit status',
      );
      await t.tap(find.byTooltip('Close session'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );

  savedLoginTests(binding);
  if (const bool.fromEnvironment('SSH_VAULT_ONLY')) return;

  testWidgets('Changed host key is refused before login', (t) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(endpoint.pinKey, 'SHA256:unexpected');
    await prefs.setString('host', endpoint.host);
    await prefs.setString('user', endpoint.user);
    await prefs.setInt('port', endpoint.port);
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await enterPassword(t);
    final connect = find.text('Open SSH shell');
    await t.ensureVisible(connect);
    await t.tap(connect);
    await until(
      t,
      () => find.textContaining('Host key changed').evaluate().isNotEmpty,
      'host key mismatch is visible',
    );
    expect(find.text('Connected'), findsNothing);
    expect(prefs.getString(endpoint.pinKey), 'SHA256:unexpected');
    await prefs.remove(endpoint.pinKey);
  });

  herdrInteractionTests(binding);
  mobileControlTests();
  paneTapTests();
  specialKeyTests();
  herdrPrefixTests();

  recoveryTests();
  testWidgets(
    'Encrypted key sign-in, terminal resizing and rejected password',
    (t) async {
      final conn = ShellConnection();
      try {
        final s = await conn.open(
          endpoint: endpoint,
          secret: 'fixture-key',
          keyText: utf8.decode(
            base64Decode(const String.fromEnvironment('SSH_TEST_KEY_B64')),
          ),
          verify: (_, bytes) => utf8.decode(bytes) == pin,
          columns: 72,
          rows: 24,
        );
        final got = StringBuffer();
        final done = terminalText(s.stdout).forEach(got.write);
        final stderr = s.stderr.drain<void>();
        s.resizeTerminal(90, 35);
        s.write(utf8.encode("stty size; printf 'KEY-%s\\n' ACCEPTED; exit\r"));
        await Future.wait([
          s.done,
          done,
          stderr,
        ]).timeout(const Duration(seconds: 15));
        expect(got.toString(), contains('35 90'));
        expect(got.toString(), contains('KEY-ACCEPTED'));
      } finally {
        conn.close();
      }
      final bad = ShellConnection();
      try {
        await expectLater(
          bad.open(
            endpoint: endpoint,
            secret: 'wrong',
            keyText: null,
            verify: (_, bytes) => utf8.decode(bytes) == pin,
            columns: 80,
            rows: 24,
          ),
          throwsA(
            predicate((e) => explainFailure(e!).contains('Sign-in failed')),
          ),
        );
      } finally {
        bad.close();
      }
    },
  );
}
