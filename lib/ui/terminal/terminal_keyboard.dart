part of 'shell_page.dart';

/// Touch keys for what the iOS keyboard lacks: Esc, Tab, Ctrl, arrows and a
/// dedicated Return, plus a keyboard show/hide toggle.
class _KeyBar extends StatelessWidget {
  const _KeyBar({
    required this.height,
    this.navigation,
    required this.ctrl,
    required this.keyboardVisible,
    required this.onCtrl,
    required this.onPaste,
    required this.onKey,
    required this.onToggleKeyboard,
  });
  final double height;
  final Widget? navigation;
  final bool ctrl, keyboardVisible;
  final VoidCallback onCtrl, onToggleKeyboard;
  final ValueChanged<String?> onPaste;
  final void Function(TerminalKey key) onKey;

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Obsidian.surface,
        border: Border(top: BorderSide(color: Obsidian.highlightMed)),
      ),
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            if (navigation != null) SizedBox(width: 152, child: navigation!),
            Expanded(
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                children: [
                  _KeyCap(
                    semanticLabel: 'Escape',
                    onPressed: () => onKey(TerminalKey.escape),
                    child: const Text('Esc', style: labelStyle),
                  ),
                  _KeyCap(
                    semanticLabel: 'Tab',
                    onPressed: () => onKey(TerminalKey.tab),
                    child: const Text('Tab', style: labelStyle),
                  ),
                  _KeyCap(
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
                    _KeyCap(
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
              color: Obsidian.highlightMed,
            ),
            const SizedBox(width: 3),
            PasteButton(onText: onPaste),
            _KeyCap(
              semanticLabel: 'Return',
              primary: true,
              minWidth: 58,
              onPressed: () => onKey(TerminalKey.enter),
              child: const Icon(Icons.keyboard_return_rounded, size: 22),
            ),
            _KeyCap(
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
            const SizedBox(width: 5),
          ],
        ),
      ),
    );
  }
}

class _KeyCap extends StatefulWidget {
  const _KeyCap({
    required this.semanticLabel,
    required this.onPressed,
    required this.child,
    this.toggled,
    this.primary = false,
    this.quiet = false,
    this.repeat = false,
    this.minWidth = 46,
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

  @override
  State<_KeyCap> createState() => _KeyCapState();
}

class _KeyCapState extends State<_KeyCap> {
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
        ? Obsidian.iris
        : widget.primary
        ? Obsidian.iris.withValues(alpha: 0.18)
        : widget.quiet
        ? Colors.transparent
        : held
        ? Obsidian.highlightMed
        : Obsidian.overlay;
    final foreground = on
        ? Obsidian.base
        : widget.primary
        ? Obsidian.iris
        : widget.quiet
        ? Obsidian.subtle
        : Obsidian.text;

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
              padding: const EdgeInsets.symmetric(horizontal: 10),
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
