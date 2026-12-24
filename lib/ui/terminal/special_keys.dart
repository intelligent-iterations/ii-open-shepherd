import 'package:flutter/material.dart';
import 'package:xterm/xterm.dart';

import '../core/theme.dart';
import 'terminal_keyboard.dart';

/// A key on the special keys panel and what it sends to the terminal.
enum SpecialKey {
  escape(TerminalKey.escape, 'Escape', label: 'Esc'),
  tab(TerminalKey.tab, 'Tab', label: 'Tab'),
  backspace(
    TerminalKey.backspace,
    'Backspace',
    icon: Icons.backspace_outlined,
    repeat: true,
  ),
  left(
    TerminalKey.arrowLeft,
    'Left arrow',
    icon: Icons.arrow_back_rounded,
    repeat: true,
  ),
  up(
    TerminalKey.arrowUp,
    'Up arrow',
    icon: Icons.arrow_upward_rounded,
    repeat: true,
  ),
  right(
    TerminalKey.arrowRight,
    'Right arrow',
    icon: Icons.arrow_forward_rounded,
    repeat: true,
  ),
  shiftTab(TerminalKey.tab, 'Shift Tab', label: '\u21e7 Tab', shift: true),
  down(
    TerminalKey.arrowDown,
    'Down arrow',
    icon: Icons.arrow_downward_rounded,
    repeat: true,
  ),
  enter(TerminalKey.enter, 'Return', icon: Icons.keyboard_return_rounded);

  const SpecialKey(
    this.key,
    this.semanticLabel, {
    this.label,
    this.icon,
    this.shift = false,
    this.repeat = false,
  });
  final TerminalKey key;
  final String semanticLabel;
  final String? label;
  final IconData? icon;
  final bool shift;

  /// Holding the key repeats it, like a hardware arrow key.
  final bool repeat;

  /// The panel's rows. The arrows form an inverted T, as on a hardware
  /// keyboard.
  static const rows = [
    [escape, tab, backspace],
    [left, up, right],
    [shiftTab, down, enter],
  ];
}

/// Sends [key] to the terminal as the matching keystroke.
void sendSpecialKey(Terminal terminal, SpecialKey key) =>
    terminal.keyInput(key.key, shift: key.shift);

/// Terminal keys shown where the system keyboard sits, for driving menus and
/// prompts without typing.
class SpecialKeysPanel extends StatelessWidget {
  const SpecialKeysPanel({
    super.key,
    required this.onKey,
    this.bottomPadding = 0,
  });
  final ValueChanged<SpecialKey> onKey;

  /// Keeps the keys clear of the home indicator.
  final double bottomPadding;

  @override
  Widget build(BuildContext context) {
    const labelStyle = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
    return ColoredBox(
      color: context.colors.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(6, 8, 6, 6 + bottomPadding),
        child: Column(
          children: [
            for (final row in SpecialKey.rows)
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final key in row)
                      Expanded(
                        child: KeyCap(
                          key: ValueKey(key),
                          semanticLabel: key.semanticLabel,
                          primary: key == SpecialKey.enter,
                          repeat: key.repeat,
                          minWidth: 0,
                          onPressed: () => onKey(key),
                          child: key.icon != null
                              ? Icon(key.icon, size: 24)
                              : Text(key.label!, style: labelStyle),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A keyboard with a wrench: the key bar's toggle for the special keys.
class SpecialKeysIcon extends StatelessWidget {
  const SpecialKeysIcon({super.key, required this.cutout});

  /// The color behind the icon. It rings the wrench to part it from the
  /// keyboard.
  final Color cutout;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 22,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        const Positioned(
          left: 0,
          top: 0,
          child: Icon(Icons.keyboard_outlined, size: 21),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: 14,
            height: 14,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: cutout, shape: BoxShape.circle),
            child: const Icon(Icons.build_rounded, size: 10),
          ),
        ),
      ],
    ),
  );
}
