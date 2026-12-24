import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/paste_button.dart';
import '../core/theme.dart';
import 'special_keys.dart';

/// The bar above the keyboard: photo and paste, Ctrl, then the special keys
/// and keyboard toggles. Every other terminal key is on the special keys panel.
class KeyBar extends StatelessWidget {
  const KeyBar({
    super.key,
    required this.height,
    this.navigation,
    required this.ctrl,
    required this.keyboardVisible,
    required this.specialKeys,
    required this.onCtrl,
    required this.onPaste,
    required this.onImages,
    required this.onPickImages,
    required this.onSpecialKeys,
    required this.onToggleKeyboard,
  });
  final double height;
  final Widget? navigation;

  /// Whether Ctrl is held for the next typed key.
  final bool ctrl;
  final bool keyboardVisible;

  /// Whether the special keys sit where the system keyboard would.
  final bool specialKeys;
  final VoidCallback onCtrl, onPickImages, onSpecialKeys, onToggleKeyboard;
  final ValueChanged<String?> onPaste;
  final ValueChanged<List<PastedImage>> onImages;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.surface,
      border: Border(top: BorderSide(color: context.colors.highlightMed)),
    ),
    child: SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Row(
          children: [
            if (navigation != null) SizedBox(width: 152, child: navigation!),
            KeyCap(
              semanticLabel: 'Insert image',
              quiet: true,
              onPressed: onPickImages,
              child: const Icon(Icons.add_photo_alternate_outlined, size: 22),
            ),
            PasteButton(onText: onPaste, onImages: onImages, compact: true),
            Expanded(
              child: Center(
                child: KeyCap(
                  semanticLabel: 'Control',
                  toggled: ctrl,
                  minWidth: 72,
                  onPressed: onCtrl,
                  child: const Text(
                    'Ctrl',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            KeyCap(
              semanticLabel: 'Special keys',
              toggled: specialKeys,
              tinted: true,
              quiet: !specialKeys,
              onPressed: onSpecialKeys,
              child: SpecialKeysIcon(
                cutout: specialKeys
                    ? Color.alphaBlend(
                        context.colors.accent.withValues(alpha: 0.18),
                        context.colors.surface,
                      )
                    : context.colors.surface,
              ),
            ),
            KeyCap(
              semanticLabel: keyboardVisible
                  ? 'Hide keyboard'
                  : 'Show keyboard',
              quiet: true,
              onPressed: onToggleKeyboard,
              child: Icon(
                keyboardVisible
                    ? Icons.keyboard_hide_rounded
                    : Icons.keyboard_rounded,
                size: 22,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class KeyCap extends StatefulWidget {
  const KeyCap({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
    this.toggled,
    this.primary = false,
    this.tinted = false,
    this.quiet = false,
    this.repeat = false,
    this.minWidth = 42,
    this.padding = 8,
  });
  final String semanticLabel;
  final VoidCallback onPressed;
  final Widget child;

  /// Non-null for modifier keys; announced as a toggle.
  final bool? toggled;
  final bool primary, quiet;

  /// Shows [toggled] as a tint, for a view that is open and not a held key.
  final bool tinted;

  /// Holding the key repeats it, like a hardware arrow key.
  final bool repeat;
  final double minWidth;

  /// Space on each side of the label inside the cap.
  final double padding;

  @override
  State<KeyCap> createState() => _KeyCapState();
}

class _KeyCapState extends State<KeyCap> {
  Timer? repeater;

  void press() {
    HapticFeedback.selectionClick();
    widget.onPressed();
  }

  void startRepeat() {
    press();
    repeater?.cancel();
    repeater = Timer.periodic(
      const Duration(milliseconds: 70),
      (_) => widget.onPressed(),
    );
    setState(() {});
  }

  void stopRepeat() {
    if (repeater == null) return;
    repeater!.cancel();
    repeater = null;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    repeater?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.toggled == true && !widget.tinted;
    final primary = widget.primary || (widget.toggled == true && widget.tinted);
    final held = repeater != null;
    final background = on
        ? context.colors.accent
        : primary
        ? context.colors.accent.withValues(alpha: 0.18)
        : widget.quiet
        ? Colors.transparent
        : held
        ? context.colors.highlightMed
        : context.colors.overlay;
    final foreground = on
        ? context.colors.base
        : primary
        ? context.colors.accent
        : widget.quiet
        ? context.colors.subtle
        : context.colors.text;

    Widget cap = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 5),
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: press,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: widget.minWidth),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: widget.padding),
              child: Center(
                widthFactor: 1,
                child: IconTheme.merge(
                  data: IconThemeData(color: foreground),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: foreground),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // The padding around each cap is tappable too, so every key keeps a full
    // bar-height touch target even when the bar is compact in landscape.
    cap = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: press,
      onLongPressStart: widget.repeat ? (_) => startRepeat() : null,
      onLongPressEnd: widget.repeat ? (_) => stopRepeat() : null,
      child: cap,
    );
    if (widget.repeat) {
      cap = Listener(
        onPointerUp: (_) => stopRepeat(),
        onPointerCancel: (_) => stopRepeat(),
        child: cap,
      );
    }

    return Semantics(
      button: true,
      label: widget.semanticLabel,
      toggled: widget.toggled,
      excludeSemantics: true,
      onTap: press,
      child: cap,
    );
  }
}
