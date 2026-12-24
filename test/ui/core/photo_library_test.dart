import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/core/photo_library.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<String> calls;
  late Future<Object?> Function() reply;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(PhotoLibrary.channel, (call) {
      calls.add(call.method);
      return reply();
    });
  });
  tearDown(
    () => messenger.setMockMethodCallHandler(PhotoLibrary.channel, null),
  );

  test('chosen photos are returned in order', () async {
    final jpg = Uint8List.fromList([255, 216, 255]);
    final png = Uint8List.fromList([137, 80, 78, 71]);
    reply = () async => [
      {'bytes': jpg, 'type': 'jpg'},
      {'bytes': png, 'type': 'png'},
    ];
    final images = await PhotoLibrary.pick();
    expect(calls, ['open']);
    expect(images?.map((i) => i.type), ['jpg', 'png']);
    expect(images?.first.bytes, jpg);
  });

  test('cancelling the picker returns null', () async {
    reply = () async => null;
    expect(await PhotoLibrary.pick(), isNull);
  });

  test('unreadable photos are left out', () async {
    reply = () async => [
      {'bytes': 'not bytes', 'type': 'jpg'},
      {'type': 'png'},
    ];
    expect(await PhotoLibrary.pick(), isEmpty);
  });

  test('a picker that cannot open is reported', () async {
    reply = () async => throw PlatformException(code: 'busy');
    expect(PhotoLibrary.pick(), throwsA(isA<PlatformException>()));
  });
}
