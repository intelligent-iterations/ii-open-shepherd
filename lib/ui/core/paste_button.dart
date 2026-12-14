import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The native iOS paste button reads another app\u2019s copied text on a deliberate tap.
class PasteButton extends StatefulWidget {
  const PasteButton({super.key, required this.onText});
  final ValueChanged<String?> onText;

  @override
  State<PasteButton> createState() => _PasteButtonState();
}

class _PasteButtonState extends State<PasteButton> {
  MethodChannel? channel;

  void attach(int id) {
    channel?.setMethodCallHandler(null);
    channel = MethodChannel('relay/paste/$id')
      ..setMethodCallHandler((call) async {
        if (mounted && call.method == 'text') {
          widget.onText(call.arguments as String?);
        }
      });
  }

  @override
  void dispose() {
    channel?.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 88,
    height: 44,
    child: defaultTargetPlatform != TargetPlatform.iOS
        ? TextButton(
            onPressed: () async {
              final text = await Clipboard.getData(Clipboard.kTextPlain);
              if (mounted) widget.onText(text?.text);
            },
            child: const Text('Paste'),
          )
        : UiKitView(
            viewType: 'relay/terminalPaste',
            onPlatformViewCreated: attach,
          ),
  );
}
