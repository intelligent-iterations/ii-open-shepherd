import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

/// Obsidian surfaces, emerald actions and cyan live indicators.
abstract final class Obsidian {
  static const base = Color(0xFF080F11);
  static const surface = Color(0xFF101B1F);
  static const overlay = Color(0xFF17272B);
  static const muted = Color(0xFF8FA4AA);
  static const subtle = Color(0xFFABC2C6);
  static const text = Color(0xFFEDFBFA);
  static const love = Color(0xFFFF8496);
  static const gold = Color(0xFFFFD382);
  static const rose = Color(0xFF58DEF4);
  static const pine = Color(0xFF40DB9F);
  static const foam = Color(0xFF5EDDF0);
  static const iris = Color(0xFF4BE5AD);
  static const highlightLow = Color(0xFF0D191B);
  static const highlightMed = Color(0xFF264144);
  static const highlightHigh = Color(0xFF416062);
}

/// Monospace stack available on iOS without bundling fonts.
const monoFamily = 'Menlo';
const monoFallback = ['Courier', 'monospace'];

/// Keep a visible glyph under the terminal cursor.
const shepherdTerminal = TerminalTheme(
  cursor: Color(0x5558DEF4),
  selection: Color(0x664BE5AD),
  foreground: Obsidian.text,
  background: Obsidian.base,
  black: Obsidian.overlay,
  red: Obsidian.love,
  green: Obsidian.pine,
  yellow: Obsidian.gold,
  blue: Color(0xff79b8ff),
  magenta: Color(0xffd8a6ff),
  cyan: Obsidian.rose,
  white: Obsidian.text,
  brightBlack: Obsidian.muted,
  brightRed: Obsidian.love,
  brightGreen: Obsidian.pine,
  brightYellow: Obsidian.gold,
  brightBlue: Obsidian.foam,
  brightMagenta: Color(0xffedcaff),
  brightCyan: Obsidian.rose,
  brightWhite: Obsidian.text,
  searchHitBackground: Color(0x80FFD382),
  searchHitBackgroundCurrent: Color(0xB358DEF4),
  searchHitForeground: Obsidian.base,
);

ThemeData buildRelayTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Obsidian.iris,
    onPrimary: Obsidian.base,
    primaryContainer: Obsidian.overlay,
    onPrimaryContainer: Obsidian.iris,
    secondary: Obsidian.rose,
    onSecondary: Obsidian.base,
    secondaryContainer: Obsidian.overlay,
    onSecondaryContainer: Obsidian.text,
    tertiary: Obsidian.foam,
    onTertiary: Obsidian.base,
    error: Obsidian.love,
    onError: Obsidian.base,
    errorContainer: Color(0xFF42232B),
    onErrorContainer: Obsidian.love,
    surface: Obsidian.base,
    onSurface: Obsidian.text,
    onSurfaceVariant: Obsidian.subtle,
    surfaceContainerLowest: Obsidian.base,
    surfaceContainerLow: Obsidian.highlightLow,
    surfaceContainer: Obsidian.surface,
    surfaceContainerHigh: Obsidian.overlay,
    surfaceContainerHighest: Obsidian.highlightMed,
    outline: Obsidian.highlightHigh,
    outlineVariant: Obsidian.highlightMed,
    inverseSurface: Obsidian.text,
    onInverseSurface: Obsidian.base,
    inversePrimary: Obsidian.pine,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    colorScheme: scheme,
    brightness: Brightness.dark,
    useMaterial3: true,
  );
  final text = base.textTheme.apply(
    bodyColor: Obsidian.text,
    displayColor: Obsidian.text,
  );
  final radius = BorderRadius.circular(14);
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    scaffoldBackgroundColor: Obsidian.base,
    canvasColor: Obsidian.base,
    textTheme: text,
    iconTheme: const IconThemeData(color: Obsidian.subtle),
    appBarTheme: const AppBarThemeData(
      backgroundColor: Obsidian.surface,
      foregroundColor: Obsidian.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Obsidian.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: const TextStyle(color: Obsidian.subtle, fontSize: 16),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? Obsidian.love
              : states.contains(WidgetState.focused)
              ? Obsidian.iris
              : Obsidian.subtle,
        ),
      ),
      hintStyle: const TextStyle(color: Obsidian.muted, fontSize: 16),
      errorStyle: const TextStyle(color: Obsidian.love, fontSize: 13),
      suffixIconColor: Obsidian.subtle,
      border: outline(Obsidian.highlightMed),
      enabledBorder: outline(Obsidian.highlightMed),
      focusedBorder: outline(Obsidian.iris, 1.6),
      errorBorder: outline(Obsidian.love),
      focusedErrorBorder: outline(Obsidian.love, 1.6),
      disabledBorder: outline(Obsidian.highlightLow),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: Obsidian.iris,
      selectionColor: Obsidian.iris.withValues(alpha: 0.35),
      selectionHandleColor: Obsidian.iris,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Obsidian.iris,
        foregroundColor: Obsidian.base,
        disabledBackgroundColor: Obsidian.highlightMed,
        disabledForegroundColor: Obsidian.subtle,
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: Obsidian.iris,
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: Obsidian.text,
        disabledForegroundColor: Obsidian.muted,
        minimumSize: const Size(44, 44),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Obsidian.iris.withValues(alpha: 0.18)
              : Obsidian.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Obsidian.iris
              : Obsidian.subtle,
        ),
        side: const WidgetStatePropertyAll(
          BorderSide(color: Obsidian.highlightMed),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Obsidian.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: Obsidian.highlightMed),
      ),
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      contentTextStyle: text.bodyLarge?.copyWith(
        color: Obsidian.subtle,
        height: 1.4,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: Obsidian.iris,
      linearTrackColor: Obsidian.highlightLow,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: Obsidian.overlay,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Obsidian.highlightMed),
      ),
      textStyle: const TextStyle(color: Obsidian.text, fontSize: 13),
    ),
    dividerTheme: const DividerThemeData(
      color: Obsidian.highlightMed,
      thickness: 1,
      space: 1,
    ),
  );
}
