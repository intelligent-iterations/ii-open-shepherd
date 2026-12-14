import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/connection_failure.dart';
import 'package:ii_open_shepherd/data/storage/device_storage.dart';
import 'package:ii_open_shepherd/domain/endpoint.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const store = MethodChannel('relay/deviceStorage');
  const endpoint = Endpoint('server.example', 2200, 'alice');
  const login = SavedLogin(endpoint, 'verified', false);
  final metadata = <String, Object>{
    'host': endpoint.host,
    'user': endpoint.user,
    'port': endpoint.port,
    'pin': login.pin,
    'usesKey': false,
  };
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    SharedPreferences.setMockInitialValues({endpoint.pinKey: login.pin});
    messenger.setMockStreamHandler(
      const EventChannel('relay/sshHosts'),
      MockStreamHandler.inline(onListen: (_, sink) => sink.success([])),
    );
    messenger.setMockMethodCallHandler(store, (call) async {
      calls.add(call);
      return switch (call.method) {
        'list' => [metadata],
        'unlock' => {...metadata, 'secret': 'fixture-only'},
        'forget' || 'save' => true,
        _ => throw MissingPluginException(),
      };
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(store, null));

  test('missing and replaced pins prevent secret retrieval', () async {
    for (final pin in [null, 'changed']) {
      await expectLater(login.unlock(pin), throwsA(isA<ConnectionFailure>()));
    }
    expect(calls, isEmpty);
  });

  test(
    'credentials must match the selected account and authentication type',
    () async {
      for (final change in [
        {'host': 'elsewhere.example'},
        {'user': 'bob'},
        {'port': 22},
        {'pin': 'other'},
        {'usesKey': true},
        {'keyText': 'unexpected'},
      ]) {
        messenger.setMockMethodCallHandler(
          store,
          (_) async => {...metadata, 'secret': 'test', ...change},
        );
        await expectLater(login.unlock(login.pin), throwsFormatException);
      }
    },
  );

  test('prefs and history never receive passwords or private keys', () async {
    await login.save('fixture-only', null);
    await const SavedLogin(
      endpoint,
      'verified',
      true,
    ).save('phrase', 'test-key');
    await login.forget();
    expect(calls.map((call) => call.method), ['save', 'save', 'forget']);
    expect(calls.last.arguments, metadata);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), {endpoint.pinKey});
  });

  test('secure store failure has no plaintext fallback', () async {
    messenger.setMockMethodCallHandler(
      store,
      (_) async => throw PlatformException(code: 'locked'),
    );
    await expectLater(
      login.save('unsaved', null),
      throwsA(isA<PlatformException>()),
    );
    expect(
      await DevicePreferences().setValue(
        'String',
        'flutter.host',
        'server.example',
      ),
      isFalse,
    );
    expect((await SharedPreferences.getInstance()).getKeys(), {
      endpoint.pinKey,
    });
  });

  testWidgets(
    'small screen lists metadata only, editing never fills a password',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      expect(find.text(login.label), findsOneWidget);
      final fields = find.byType(TextFormField);
      await t.ensureVisible(fields.first);
      await t.enterText(fields.first, 'other.example');
      await t.testTextInput.receiveAction(TextInputAction.next);
      await t.pumpAndSettle();
      expect(t.widget<TextFormField>(fields.last).controller!.text, isEmpty);
      expect(calls.map((c) => c.method), ['list']);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('cancel preserves a login and confirmation removes it', (
    t,
  ) async {
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    for (final choice in ['Cancel', 'Forget']) {
      final forget = find.byTooltip('Forget ${login.label}');
      await t.ensureVisible(forget);
      await t.tap(forget);
      await t.pumpAndSettle();
      await t.tap(find.text(choice));
      await t.pumpAndSettle();
    }
    expect(find.text(login.label), findsNothing);
    expect(calls.map((c) => c.method), ['list', 'forget']);
  });
}
