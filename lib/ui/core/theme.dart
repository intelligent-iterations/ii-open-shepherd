import 'package:flutter/material.dart';

import 'palettes.dart';
import 'shepherd_colors.dart';

export 'palettes.dart';
export 'shepherd_colors.dart';

/// Monospace stack available on iOS without bundling fonts.
const monoFamily = 'Menlo';
const monoFallback = ['Courier', 'monospace'];

ThemeData buildRelayTheme([ShepherdTheme theme = ShepherdTheme.rosePine]) {
  final colors = ShepherdColors(theme);
  final scheme = ColorScheme(
    brightness: colors.brightness,
    primary: colors.accent,
    onPrimary: colors.base,
    primaryContainer: colors.overlay,
    onPrimaryContainer: colors.accent,
    secondary: colors.live,
    onSecondary: colors.base,
    secondaryContainer: colors.overlay,
    onSecondaryContainer: colors.text,
    tertiary: colors.warning,
    onTertiary: colors.base,
    error: colors.error,
    onError: colors.base,
    errorContainer: Color.lerp(colors.base, colors.error, 0.12)!,
    onErrorContainer: colors.error,
    surface: colors.base,
    onSurface: colors.text,
    onSurfaceVariant: colors.subtle,
    surfaceContainerLowest: colors.base,
    surfaceContainerLow: colors.highlightLow,
    surfaceContainer: colors.surface,
    surfaceContainerHigh: colors.overlay,
    surfaceContainerHighest: colors.highlightMed,
    outline: colors.highlightHigh,
    outlineVariant: colors.highlightMed,
    inverseSurface: colors.text,
    onInverseSurface: colors.base,
    inversePrimary: colors.base,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  final base = ThemeData(
    colorScheme: scheme,
    extensions: [colors],
    brightness: colors.brightness,
    useMaterial3: true,
  );
  final text = base.textTheme.apply(
    bodyColor: colors.text,
    displayColor: colors.text,
  );
  final radius = BorderRadius.circular(14);
  OutlineInputBorder outline(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    scaffoldBackgroundColor: colors.base,
    canvasColor: colors.base,
    textTheme: text,
    iconTheme: IconThemeData(color: colors.subtle),
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      foregroundColor: colors.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      systemOverlayStyle: colors.systemStyle,
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: TextStyle(color: colors.subtle, fontSize: 16),
      floatingLabelStyle: WidgetStateTextStyle.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.error)
              ? colors.error
              : states.contains(WidgetState.focused)
              ? colors.accent
              : colors.subtle,
        ),
      ),
      hintStyle: TextStyle(color: colors.muted, fontSize: 16),
      errorStyle: TextStyle(color: colors.error, fontSize: 13),
      suffixIconColor: colors.subtle,
      border: outline(colors.highlightMed),
      enabledBorder: outline(colors.highlightMed),
      focusedBorder: outline(colors.accent, 1.6),
      errorBorder: outline(colors.error),
      focusedErrorBorder: outline(colors.error, 1.6),
      disabledBorder: outline(colors.highlightLow),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: colors.accent,
      selectionColor: colors.accent.withValues(alpha: 0.35),
      selectionHandleColor: colors.accent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: colors.accent,
        foregroundColor: colors.base,
        disabledBackgroundColor: colors.highlightMed,
        disabledForegroundColor: colors.subtle,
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
        foregroundColor: colors.accent,
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: colors.text,
        disabledForegroundColor: colors.muted,
        minimumSize: const Size(44, 44),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 46)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? colors.accent.withValues(alpha: 0.18)
              : colors.surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? colors.accent : colors.subtle,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: colors.highlightMed)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: radius),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: colors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: colors.highlightMed),
      ),
      titleTextStyle: text.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.3,
      ),
      contentTextStyle: text.bodyLarge?.copyWith(
        color: colors.subtle,
        height: 1.4,
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colors.accent,
      linearTrackColor: colors.highlightLow,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: colors.overlay,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.highlightMed),
      ),
      textStyle: TextStyle(color: colors.text, fontSize: 13),
    ),
    dividerTheme: DividerThemeData(
      color: colors.highlightMed,
      thickness: 1,
      space: 1,
    ),
  );
}
