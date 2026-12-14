import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/completion_watch.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('relay/completionWatch');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  late CompletionWatch watch;
  int updates = 0;
  setUp(() {
    calls.clear();
    updates = 0;
    watch = CompletionWatch(() => updates++);
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });
  tearDown(() {
    watch.stop();
    messenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('an explicit watch ends after a real delivery', (t) async {
    watch.checked(delivered: false);
    expect(calls, isEmpty);
    expect(await watch.begin(), isTrue);
    expect(await watch.begin(), isFalse);
    watch.checked(delivered: false);
    watch.checked(delivered: true);
    watch.checked(delivered: true);
    await t.pump();
    expect(watch.active, isFalse);
    expect(calls.map((v) => v.method), ['begin', 'checked', 'finish']);
    expect(calls.first.arguments['checks'], 90);
    expect(calls[1].arguments['checks'], 1);
    expect(calls.last.arguments['success'], 1);
  });

  testWidgets('unchanged checks are bounded by count and time', (t) async {
    await watch.begin();
    for (int i = 0; i < 90; i++) {
      watch.checked(delivered: false);
    }
    expect(watch.active, isFalse);
    await watch.begin();
    await t.pump(const Duration(minutes: 15));
    expect(watch.active, isFalse);
    expect(calls.where((v) => v.method == 'finish').length, 2);
  });

  testWidgets('iOS expiration only ends its own batch', (t) async {
    Future<void> expire(int id) async {
      final ByteData data = const StandardMethodCodec().encodeMethodCall(
        MethodCall('expired', id),
      );
      await messenger.handlePlatformMessage(channel.name, data, (_) {});
    }

    await watch.begin();
    final id = calls.first.arguments['id'] as int;
    await expire(id - 1);
    expect(watch.active, isTrue);
    await expire(id);
    expect(watch.active, isFalse);
    expect(updates, 2);
    await t.pump(const Duration(minutes: 16));
    expect(calls.length, 1);
  });

  testWidgets('denied requests never claim to be running', (t) async {
    messenger.setMockMethodCallHandler(channel, (_) async => false);
    expect(await watch.begin(), isFalse);
    expect(watch.active, isFalse);
    expect(updates, 0);
  });
}
