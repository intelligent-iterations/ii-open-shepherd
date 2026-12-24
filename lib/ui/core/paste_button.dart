import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme.dart';

/// An image from the clipboard or photo library. [type] is png, jpg, gif or webp.
typedef PastedImage = ({Uint8List bytes, String type});

/// Reads the image list a native paste or photo picker returns.
List<PastedImage> readPastedImages(Object? items) => [
  for (final item in items is List ? items : const [])
    if (item case {'bytes': Uint8List bytes, 'type': String type})
      (bytes: bytes, type: type),
];

/// The native iOS paste button reads another app\u2019s copied text on a deliberate tap.
/// With [onImages], a copied image is delivered instead of text. An empty
/// list means the clipboard held an image that could not be read.
class PasteButton extends StatefulWidget {
  const PasteButton({
    super.key,
    required this.onText,
    this.onImages,
    this.compact = false,
  });
  final ValueChanged<String?> onText;
  final ValueChanged<List<PastedImage>>? onImages;

  /// Shows only the paste icon, sized like a terminal key.
  final bool compact;

  @override
  State<PasteButton> createState() => _PasteButtonState();
}

class _PasteButtonState extends State<PasteButton> {
  static const _clipboardImages = MethodChannel('relay/clipboardImages');
  MethodChannel? channel;

  void attach(int id) {
    channel?.setMethodCallHandler(null);
    channel = MethodChannel('relay/paste/$id')
      ..setMethodCallHandler((call) async {
        if (!mounted) return;
        if (call.method == 'text') widget.onText(call.arguments as String?);
        if (call.method == 'images') deliver(call.arguments);
      });
  }

  void deliver(Object? items) => widget.onImages?.call(readPastedImages(items));

  // Android returns null when the clipboard holds no image.
  Future<void> pasteOther() async {
    if (widget.onImages != null) {
      final images = await _clipboardImages
          .invokeMethod<List<Object?>>('read')
          .catchError((Object _) => null);
      if (!mounted) return;
      if (images != null) return deliver(images);
    }
    final text = await Clipboard.getData(Clipboard.kTextPlain);
    if (mounted) widget.onText(text?.text);
  }

  @override
  void dispose() {
    channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.compact;
    final button = SizedBox(
      width: compact ? 46 : 88,
      height: 44,
      child: defaultTargetPlatform != TargetPlatform.iOS
          ? compact
                ? IconButton(
                    tooltip: 'Paste',
                    onPressed: pasteOther,
                    icon: const Icon(Icons.content_paste_rounded, size: 22),
                  )
                : TextButton(onPressed: pasteOther, child: const Text('Paste'))
          : UiKitView(
              key: ValueKey((
                context.colors.theme,
                widget.onImages != null,
                compact,
              )),
              viewType: 'relay/terminalPaste',
              creationParamsCodec: const StandardMessageCodec(),
              creationParams: {
                'foreground': context.colors.text.toARGB32(),
                'background': context.colors.overlay.toARGB32(),
                'images': widget.onImages != null,
                'compact': compact,
              },
              onPlatformViewCreated: attach,
            ),
    );
    if (!compact) return button;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: button,
    );
  }
}
