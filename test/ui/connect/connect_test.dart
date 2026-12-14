import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/domain/endpoint.dart';
import 'package:ii_open_shepherd/domain/tailnet_host.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> openAdvanced(WidgetTester t) async {
  if (find.text('Mobile UI').evaluate().isNotEmpty) return;
  final button = find.text('Advanced');
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('relay/deviceStorage'),
          (call) async => call.method == 'list' ? [] : null,
        );
  });
  testWidgets('keyboard dismissal cannot give a dialog negative insets', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({'discoveryIntroSeen': true});
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
    );
    t.view.viewInsets = const FakeViewPadding(bottom: -120);
    addTearDown(t.view.resetViewInsets);
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    final context = t.element(find.byType(Scaffold));
    expect(MediaQuery.viewInsetsOf(context).bottom, 0);
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(title: Text('Paste')),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
  testWidgets('Bonjour starts on request and stops when hidden', (t) async {
    int started = 0;
    int stopped = 0;
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(
        onListen: (_, sink) {
          started++;
          sink.success([
            {'name': 'Studio', 'host': 'studio.local', 'port': 22},
          ]);
        },
        onCancel: (_) {
          stopped++;
        },
      ),
    );
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    expect(started, 0);
    expect(find.textContaining('Local Network access'), findsNothing);
    await t.tap(find.text('Find nearby'));
    await t.pumpAndSettle();
    expect(find.textContaining('Local Network access'), findsOneWidget);
    await t.tap(find.text('Find nearby servers'));
    await t.pumpAndSettle();
    expect(find.text('Studio'), findsOneWidget);
    expect(started, 1);
    await t.tap(find.text('Studio'));
    await t.pumpAndSettle();
    expect(find.text('studio.local'), findsOneWidget);
    expect(find.text('Username'), findsOneWidget);
    await t.tap(find.byTooltip('Change server'));
    await t.pumpAndSettle();
    expect(stopped, 1);
    expect(find.text('Studio'), findsNothing);
    await t.tap(find.text('Find nearby'));
    await t.pumpAndSettle();
    expect(find.text('Studio'), findsOneWidget);
    expect(started, 2);
    await t.tap(find.byTooltip('Hide nearby hosts'));
    await t.pumpAndSettle();
    expect(stopped, 2);
    expect(find.text('Studio'), findsNothing);
  });
  testWidgets(
    'Manual setup is remembered and the empty browser can be stopped',
    (t) async {
      var started = 0;
      t.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('relay/sshHosts'),
        MockStreamHandler.inline(
          onListen: (_, sink) {
            started++;
            sink.success([]);
          },
        ),
      );
      SharedPreferences.setMockInitialValues({});
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      await t.tap(find.text('Find nearby'));
      await t.pumpAndSettle();
      await t.tap(find.text('Enter address manually'));
      await t.pumpAndSettle();
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      expect(started, 0);
      expect(find.text('Find your SSH server?'), findsNothing);
      await t.tap(find.text('Find nearby'));
      await t.pumpAndSettle();
      expect(find.textContaining('Looking for SSH'), findsOneWidget);
      await t.pump(const Duration(seconds: 9));
      expect(find.textContaining('No servers found'), findsOneWidget);
      await t.tap(find.text('Stop search'));
      await t.pumpAndSettle();
      expect(find.textContaining('No servers found'), findsNothing);
    },
  );

  testWidgets('Herdr and discovery consent belong to one SSH account', (
    t,
  ) async {
    const account = Endpoint('server.example', 22, 'alice');
    SharedPreferences.setMockInitialValues({
      'host': account.host,
      'user': account.user,
      account.pluginKey: true,
      const Endpoint('server.example', 22, 'bob').pluginKey: false,
      'peers.${account.pluginKey}': true,
      '$directoryKey.${account.pluginKey}':
          '[{"name":"example-peer","host":"100.64.0.1","port":22}]',
    });
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
    );
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await openAdvanced(t);
    expect(find.text('Show my Tailscale devices'), findsOneWidget);
    expect(find.text('example-peer'), findsOneWidget);
    expect(find.text('Open Herdr at startup'), findsOneWidget);
    await t.ensureVisible(find.byTooltip('Continue'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Continue'));
    await t.pumpAndSettle();
    await openAdvanced(t);
    final user = find.byType(TextFormField).first;
    await t.ensureVisible(user);
    await t.enterText(user, 'bob');
    await t.pumpAndSettle();
    expect(find.text('Show my Tailscale devices'), findsNothing);
    expect(find.text('example-peer'), findsNothing);
    expect(find.text('Open Herdr at startup'), findsNothing);
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });

  testWidgets('Privacy is visible offline and a changed pin prevents startup', (
    t,
  ) async {
    const account = Endpoint('example.test', 22, 'jamie');
    SharedPreferences.setMockInitialValues({
      'host': account.host,
      'user': account.user,
      account.pinKey: 'changed',
      account.pluginKey: true,
      account.autoHerdrKey: true,
    });
    final calls = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('relay/deviceStorage'),
      (call) async {
        calls.add(call.method);
        if (call.method == 'list') {
          return [
            {
              'host': account.host,
              'port': account.port,
              'user': account.user,
              'pin': 'old',
              'usesKey': false,
            },
          ];
        }
        throw StateError('Unexpected credential access');
      },
    );
    t.binding.defaultBinaryMessenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
    );
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    expect(calls, ['list']);
    expect(find.text('Open Shepherd'), findsOneWidget);
    await openAdvanced(t);
    await t.ensureVisible(find.text('Privacy and connections'));
    await t.pumpAndSettle();
    await t.tap(find.text('Privacy and connections'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('We collect no personal details'),
      findsOneWidget,
    );
    await t.ensureVisible(find.text("Done"));
    await t.pumpAndSettle();
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    await openAdvanced(t);
    final toggle = find.text('Open Herdr at startup');
    await t.ensureVisible(toggle);
    await t.pumpAndSettle();
    await t.tap(toggle);
    await t.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getBool(account.autoHerdrKey),
      false,
    );
    expect(calls, ['list']);
  });

  for (final size in [
    const Size(320, 568),
    const Size(667, 375),
    const Size(430, 932),
  ]) {
    testWidgets('Connection form works at ${size.width} by ${size.height}', (
      t,
    ) async {
      t.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('relay/sshHosts'),
        MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
      );
      SharedPreferences.setMockInitialValues({});
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Open Herdr'), findsNothing);
      expect(find.text('Find your SSH server?'), findsNothing);
      final next = find.byTooltip('Continue');
      await t.ensureVisible(next);
      await t.tap(next);
      await t.pumpAndSettle();
      expect(find.text('Enter a hostname or IP.'), findsOneWidget);
      await t.enterText(find.byType(TextFormField), 'mac.local:2233');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(find.text('mac.local:2233'), findsOneWidget);
      expect(find.text('Open Herdr'), findsOneWidget);
      final button = find.text('Open SSH shell');
      await t.ensureVisible(button);
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('Enter your username.'), findsOneWidget);
      final key = find.text('Private key');
      await t.ensureVisible(key);
      await t.tap(key);
      await t.pumpAndSettle();
      expect(find.textContaining('Choose key'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Validate the destination before showing credentials', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    final fields = find.byType(TextFormField);
    Future<void> submit(String value) async {
      await t.enterText(fields.first, value);
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
    }

    for (final invalid in [
      'bad input',
      'mac.local:65536',
      'ssh://user:secret@mac.local',
    ]) {
      await submit(invalid);
      expect(find.text('Enter a hostname or IP.'), findsOneWidget);
      expect(fields, findsOneWidget);
    }
    await submit('ssh://sam@[2001:db8::1]:2222');
    expect(find.text('[2001:db8::1]:2222'), findsOneWidget);
    expect(t.widget<TextFormField>(fields.first).controller!.text, 'sam');
    await t.enterText(fields.last, 'discard this');
    await t.tap(find.byTooltip('Change server'));
    await t.pumpAndSettle();
    await submit('work.local');
    expect(t.widget<TextFormField>(fields.first).controller!.text, isEmpty);
    expect(t.widget<TextFormField>(fields.last).controller!.text, isEmpty);
  });

  testWidgets('Advanced stays compact and keeps discovery one tap away', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(320, 540));
    addTearDown(() => t.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({'discoveryIntroSeen': true});
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    final control = find.widgetWithText(TextButton, 'Advanced');
    expect(t.getSize(control).width, lessThan(140));
    expect(t.getSize(control).height, greaterThanOrEqualTo(44));
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.text('Try demo session'), findsNothing);
    expect(find.text('Find nearby').hitTestable(), findsOneWidget);
    expect(find.text('Open SSH shell'), findsNothing);
    expect(t.getBottomRight(control).dx, greaterThan(290));
    expect(t.getBottomRight(control).dy, greaterThan(510));
    await t.tap(find.byType(TextFormField));
    addTearDown(t.view.resetViewInsets);
    t.view.viewInsets = FakeViewPadding(bottom: 260 * t.view.devicePixelRatio);
    await t.pumpAndSettle();
    expect(t.getBottomRight(control).dy, lessThanOrEqualTo(280));
    expect(control.hitTestable(), findsOneWidget);
    await openAdvanced(t);
    t.view.resetViewInsets();
    await t.pumpAndSettle();
    expect(find.byType(SwitchListTile), findsNWidgets(3));
    expect(find.text('Try demo session').hitTestable(), findsOneWidget);
    final tailscale = find.text('Show my Tailscale devices');
    await t.ensureVisible(tailscale);
    await t.pumpAndSettle();
    await t.tap(tailscale);
    await t.pumpAndSettle();
    await t.ensureVisible(control);
    await t.pumpAndSettle();
    await t.tap(control);
    await t.pumpAndSettle();
    expect(tailscale, findsNothing);
    await openAdvanced(t);
    expect(
      t
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Show my Tailscale devices'),
          )
          .value,
      isTrue,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('Mobile UI defaults on but startup and Tailscale stay off', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({'discoveryIntroSeen': true});
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await openAdvanced(t);
    bool value(String label) => t
        .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, label))
        .value;
    expect(value('Mobile UI'), isTrue);
    expect(value('Open Herdr at startup'), isFalse);
    expect(value('Show my Tailscale devices'), isFalse);
    final mobile = find.text('Mobile UI');
    await t.ensureVisible(mobile);
    await t.tap(mobile);
    await t.pumpAndSettle();
    expect(find.textContaining('slower'), findsOneWidget);
    expect(find.textContaining('notifications'), findsWidgets);
    await t.tap(find.text('Keep Mobile UI'));
    await t.pumpAndSettle();
    expect(value('Mobile UI'), isTrue);
    await t.tap(mobile);
    await t.pumpAndSettle();
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    expect(value('Mobile UI'), isTrue);
  });

  testWidgets('Native mode follows an unfinished login and can be reversed', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 540);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({'discoveryIntroSeen': true});
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    Future<void> tap(String text) async {
      final control = find.text(text);
      await Scrollable.ensureVisible(t.element(control), alignment: .5);
      await t.pumpAndSettle();
      await t.tap(control);
      await t.pumpAndSettle();
    }

    await openAdvanced(t);
    await tap('Mobile UI');
    await tap('Use native TUI');
    final fields = find.byType(TextFormField);
    await t.enterText(fields.first, 'sam@host.example');
    await t.testTextInput.receiveAction(TextInputAction.next);
    await t.pumpAndSettle();
    expect(t.widget<TextFormField>(fields.first).controller!.text, 'sam');
    await openAdvanced(t);
    await t.pumpAndSettle();
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
    expect(find.text('Open Herdr at startup'), findsNothing);
    expect(find.text('Show my Tailscale devices'), findsNothing);
    await tap('Mobile UI');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Open Herdr at startup'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Confirmed native mode only changes the verified account', (
    t,
  ) async {
    const ep = Endpoint('desk.example', 22, 'jules');
    const other = Endpoint('desk.example', 22, 'lee');
    SharedPreferences.setMockInitialValues({
      'host': ep.host,
      'user': ep.user,
      ep.pinKey: 'verified',
      ep.pluginKey: true,
      ep.autoHerdrKey: true,
      other.pluginKey: true,
      other.autoHerdrKey: true,
    });
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await openAdvanced(t);
    final mobile = find.text('Mobile UI');
    await t.ensureVisible(mobile);
    await t.tap(mobile);
    await t.pumpAndSettle();
    await t.tap(find.text('Use native TUI'));
    await t.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(ep.pluginKey), isFalse);
    expect(prefs.getBool(ep.autoHerdrKey), isFalse);
    expect(prefs.getBool(other.pluginKey), isTrue);
    expect(prefs.getBool(other.autoHerdrKey), isTrue);
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await openAdvanced(t);
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });
}
