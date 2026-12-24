import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/core/paste_button.dart';

void main() {
  const images = MethodChannel('relay/clipboardImages');
  late List<String> calls;
  late Object? clipboardImages;
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    calls = [];
    clipboardImages = null;
    messenger.setMockMethodCallHandler(images, (call) async {
      calls.add(call.method);
      return clipboardImages;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') return {'text': 'copied text'};
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(images, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  void androidTest(String name, Future<void> Function(WidgetTester) body) =>
      testWidgets(
        name,
        body,
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );

  Future<(List<String?>, List<List<PastedImage>>)> tapPaste(
    WidgetTester t, {
    required bool acceptImages,
    bool compact = false,
  }) async {
    final texts = <String?>[];
    final pasted = <List<PastedImage>>[];
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PasteButton(
            onText: texts.add,
            onImages: acceptImages ? pasted.add : null,
            compact: compact,
          ),
        ),
      ),
    );
    await t.tap(compact ? find.byTooltip('Paste') : find.text('Paste'));
    await t.pumpAndSettle();
    return (texts, pasted);
  }

  androidTest('a copied image is pasted instead of text', (t) async {
    final png = Uint8List.fromList([137, 80, 78, 71]);
    clipboardImages = [
      {'bytes': png, 'type': 'png'},
      {'type': 'png'},
    ];
    final (texts, pasted) = await tapPaste(t, acceptImages: true);
    expect(texts, isEmpty);
    expect(pasted, hasLength(1));
    expect(pasted.single, hasLength(1));
    expect(pasted.single.single.bytes, png);
    expect(pasted.single.single.type, 'png');
  });

  androidTest('an unreadable image reports an empty paste', (t) async {
    clipboardImages = <Object?>[];
    final (texts, pasted) = await tapPaste(t, acceptImages: true);
    expect(texts, isEmpty);
    expect(pasted, [isEmpty]);
  });

  androidTest('text is pasted when the clipboard holds no image', (t) async {
    final (texts, pasted) = await tapPaste(t, acceptImages: true);
    expect(calls, ['read']);
    expect(texts, ['copied text']);
    expect(pasted, isEmpty);
  });

  androidTest('fields that take text never read clipboard images', (t) async {
    clipboardImages = [
      {'bytes': Uint8List(1), 'type': 'png'},
    ];
    final (texts, _) = await tapPaste(t, acceptImages: false);
    expect(calls, isEmpty);
    expect(texts, ['copied text']);
  });

  androidTest('the key bar paste is an icon that pastes images', (t) async {
    clipboardImages = [
      {
        'bytes': Uint8List.fromList([1]),
        'type': 'png',
      },
    ];
    final (texts, pasted) = await tapPaste(
      t,
      acceptImages: true,
      compact: true,
    );
    expect(find.text('Paste'), findsNothing);
    expect(t.getSize(find.byType(IconButton)).width, 46);
    expect(texts, isEmpty);
    expect(pasted.single.single.type, 'png');
  });
}
