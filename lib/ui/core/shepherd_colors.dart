import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import 'palettes.dart';

extension ShepherdContext on BuildContext {
  ShepherdColors get colors =>
      Theme.of(this).extension<ShepherdColors>() ?? ShepherdColors.fallback;
}

/// The same palette drives Material surfaces, agent status and the SSH renderer.
class ShepherdColors extends ThemeExtension<ShepherdColors> {
  ShepherdColors(this.theme);
  static final fallback = ShepherdColors(ShepherdTheme.rosePine);
  final ShepherdTheme theme;

  Color get base => theme.base;
  Color get surface => theme.surface;
  // Some palettes use very strong separators for the second surface.
  // Keep the keyboard and popup backgrounds close to the terminal canvas.
  late final overlay = Color.lerp(theme.surface, theme.overlay, 0.55)!;
  Brightness get brightness => theme.brightness;
  bool get _dark => brightness == Brightness.dark;
  SystemUiOverlayStyle get systemStyle =>
      (_dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        systemNavigationBarColor: surface,
      );

  // Some TUI swatches are designed for large areas or decorations. Adjust
  // small labels only as far as needed to read them on each panel.
  late final _lightness = [
    base,
    surface,
    overlay,
  ].map((c) => c.computeLuminance()).toList();
  Color _ink(Color color, {bool terminalOnly = false}) {
    final backgrounds = terminalOnly ? [_lightness.first] : _lightness;
    final target = _dark ? Colors.white : Colors.black;
    for (var i = 0; i < 20; i++) {
      final ink = Color.lerp(color, target, i / 20)!;
      final l = ink.computeLuminance();
      if (backgrounds.every(
        (bg) => (math.max(l, bg) + 0.05) / (math.min(l, bg) + 0.05) >= 4.5,
      )) {
        return ink;
      }
    }
    return target;
  }

  late final text = _ink(theme.text);
  late final subtle = _ink(theme.subtle);
  late final muted = _ink(Color.lerp(theme.subtle, base, 0.2)!);
  late final accent = _ink(theme.accent);
  late final error = _ink(theme.red);
  late final warning = _ink(theme.yellow);
  late final live = _ink(theme.cyan);
  late final success = _ink(theme.green);
  late final highlightLow = Color.lerp(base, surface, 0.6)!;
  late final highlightMed = Color.lerp(surface, text, 0.13)!;
  late final highlightHigh = Color.lerp(surface, text, 0.32)!;

  // Use translucent selections and cursor so the underlying glyph stays visible.
  late final terminal = TerminalTheme(
    cursor: accent.withValues(alpha: 0.36),
    selection: accent.withValues(alpha: 0.28),
    foreground: text,
    background: base,
    black: _dark ? overlay : text,
    white: _dark ? text : surface,
    red: _ink(theme.red, terminalOnly: true),
    green: _ink(theme.green, terminalOnly: true),
    yellow: _ink(theme.yellow, terminalOnly: true),
    blue: _ink(theme.blue, terminalOnly: true),
    magenta: _ink(theme.magenta, terminalOnly: true),
    cyan: _ink(theme.cyan, terminalOnly: true),
    brightBlack: muted,
    brightRed: error,
    brightGreen: success,
    brightYellow: warning,
    brightBlue: _ink(theme.blue),
    brightMagenta: _ink(theme.magenta),
    brightCyan: live,
    brightWhite: _dark ? Colors.white : base,
    searchHitBackground: warning,
    searchHitBackgroundCurrent: live,
    searchHitForeground: base,
  );

  @override
  ShepherdColors copyWith({ShepherdTheme? theme}) =>
      theme == null ? this : ShepherdColors(theme);

  @override
  ShepherdColors lerp(ShepherdColors? other, double t) =>
      t < 0.5 || other == null ? this : other;
}
