import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../core/paste_button.dart';
import '../core/theme.dart';
import 'special_keys.dart';

/// Touch keys for what the iOS keyboard lacks: Esc, Tab, Ctrl, arrows and a
/// dedicated Return, then the special keys and keyboard toggles.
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
    required this.onKey,
    required this.onSpecialKeys,
    required this.onToggleKeyboard,
  });
  final double height;
  final Widget? navigation;
  final bool ctrl, keyboardVisible;

  /// Whether the special keys sit where the system keyboard would.
  final bool specialKeys;
  final VoidCallback onCtrl, onPickImages, onSpecialKeys, onToggleKeyboard;
  final ValueChanged<String?> onPaste;
  final ValueChanged<List<PastedImage>> onImages;
  final void Function(TerminalKey key) onKey;

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.highlightMed)),
      ),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            if (navigation != null) SizedBox(width: 152, child: navigation!),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 3),
                children: [
                  KeyCap(
                    semanticLabel: 'Escape',
                    onPressed: () => onKey(TerminalKey.escape),
                    child: const Text('Esc', style: labelStyle),
                  ),
                  KeyCap(
                    semanticLabel: 'Tab',
                    onPressed: () => onKey(TerminalKey.tab),
                    child: const Text('Tab', style: labelStyle),
                  ),
                  KeyCap(
                    semanticLabel: 'Control',
                    toggled: ctrl,
                    onPressed: onCtrl,
                    child: const Text('Ctrl', style: labelStyle),
                  ),
                  const SizedBox(width: 8),
                  for (final (icon, label, key) in const [
                    (
                      Icons.keyboard_arrow_left_rounded,
                      'Left arrow',
                      TerminalKey.arrowLeft,
                    ),
                    (
                      Icons.keyboard_arrow_down_rounded,
                      'Down arrow',
                      TerminalKey.arrowDown,
                    ),
                    (
                      Icons.keyboard_arrow_up_rounded,
                      'Up arrow',
                      TerminalKey.arrowUp,
                    ),
                    (
                      Icons.keyboard_arrow_right_rounded,
                      'Right arrow',
                      TerminalKey.arrowRight,
                    ),
                  ])
                    KeyCap(
                      semanticLabel: label,
                      repeat: true,
                      onPressed: () => onKey(key),
                      child: Icon(icon, size: 26),
                    ),
                ],
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.symmetric(vertical: 12),
              color: context.colors.highlightMed,
            ),
            KeyCap(
              semanticLabel: 'Insert image',
              onPressed: onPickImages,
              child: const Icon(Icons.add_photo_alternate_rounded, size: 22),
            ),
            // An icon keeps Ctrl in view on a standard-width phone.
            PasteButton(onText: onPaste, onImages: onImages, compact: true),
            KeyCap(
              semanticLabel: 'Return',
              primary: true,
              minWidth: 50,
              onPressed: () => onKey(TerminalKey.enter),
              child: const Icon(Icons.keyboard_return_rounded, size: 22),
            ),
            KeyCap(
              semanticLabel: 'Special keys',
              toggled: specialKeys,
              quiet: !specialKeys,
              minWidth: 34,
              padding: 6,
              onPressed: onSpecialKeys,
              child: SpecialKeysIcon(
                cutout: specialKeys
                    ? context.colors.accent
                    : context.colors.surface,
              ),
            ),
            KeyCap(
              semanticLabel: keyboardVisible
                  ? 'Hide keyboard'
                  : 'Show keyboard',
              quiet: true,
              minWidth: 34,
              padding: 6,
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
    );
  }
}

class KeyCap extends StatefulWidget {
  const KeyCap({
    super.key,
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
    this.toggled,
    this.primary = false,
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
    final on = widget.toggled == true;
    final held = repeater != null;
    final background = on
        ? context.colors.accent
        : widget.primary
        ? context.colors.accent.withValues(alpha: 0.18)
        : widget.quiet
        ? Colors.transparent
        : held
        ? context.colors.highlightMed
        : context.colors.overlay;
    final foreground = on
        ? context.colors.base
        : widget.primary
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
