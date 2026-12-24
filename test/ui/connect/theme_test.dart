import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:ii_open_shepherd/ui/core/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xterm/xterm.dart';

Future<void> tap(WidgetTester tester, String title) async {
  final target = find.text(title);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

ShepherdColors current(WidgetTester tester) =>
    tester.element(find.byType(Scaffold).last).colors;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('relay/deviceStorage'),
          (call) async => call.method == 'list' ? [] : null,
        );
  });

  test('all built-in Herdr choices have unique, stable settings', () {
    const ids = {
      'catppuccin',
      'catppuccin-latte',
      'terminal',
      'tokyo-night',
      'tokyo-night-day',
      'dracula',
      'nord',
      'gruvbox',
      'gruvbox-light',
      'one-dark',
      'one-light',
      'solarized',
      'solarized-light',
      'kanagawa',
      'kanagawa-lotus',
      'rose-pine',
      'rose-pine-dawn',
      'vesper',
    };
    expect(ShepherdTheme.values, hasLength(ids.length));
    expect(ShepherdTheme.values.map((theme) => theme.id).toSet(), ids);
    expect(ShepherdTheme.fromId('lost'), ShepherdTheme.rosePine);
    expect(ShepherdTheme.fromId(1), ShepherdTheme.rosePine);
    expect(ShepherdTheme.terminal.base, const Color(0xff080f11));
  });

  test('every palette styles the terminal and keeps action text readable', () {
    for (final theme in ShepherdTheme.values) {
      final material = buildRelayTheme(theme);
      final colors = material.extension<ShepherdColors>()!;
      expect(material.scaffoldBackgroundColor, theme.base);
      expect(material.brightness, theme.brightness);
      expect(colors.terminal.background, theme.base);
      expect(colors.terminal.red, isNot(colors.terminal.cyan));
      expect(colors.terminal.foreground, colors.text);
      expect(colors.terminal.cursor.a, inExclusiveRange(0, 1));
      final terminal = colors.terminal;
      for (final panel in [colors.base, colors.surface, colors.overlay]) {
        for (final ink in [
          if (panel == colors.base) ...[
            terminal.red,
            terminal.green,
            terminal.blue,
            terminal.cyan,
            terminal.yellow,
            terminal.magenta,
          ],
          colors.text,
          colors.subtle,
          colors.muted,
          colors.accent,
          colors.error,
          colors.live,
          colors.warning,
          colors.success,
        ]) {
          final a = panel.computeLuminance();
          final b = ink.computeLuminance();
          expect(
            (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05),
            greaterThanOrEqualTo(4.5),
            reason: theme.label,
          );
        }
      }
    }
  });

  testWidgets('Rosé Pine on first use with appearance tucked under Advanced', (
    t,
  ) async {
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    expect(current(t).theme, ShepherdTheme.rosePine);
    expect(current(t).terminal.background, const Color(0xff191724));
    expect(current(t).accent, const Color(0xffc4a7e7));
    expect(find.text('Theme'), findsNothing);
    await tap(t, 'Advanced');
    expect(find.text('Rosé Pine'), findsOneWidget);
    await tap(t, 'Theme');
    expect(find.text('SSH address'), findsNothing);
    expect(find.text('Try demo session'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('Dark'), findsOneWidget);
    expect(find.text('Light'), findsOneWidget);
    for (final theme in ShepherdTheme.values) {
      expect(find.text(theme.label), findsOneWidget);
    }
  });

  testWidgets(
    'apply immediately, preserve the SSH form and restore on restart',
    (t) async {
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField).first, 'user@example.org');
      await tap(t, 'Advanced');
      await tap(t, 'Theme');
      await tap(t, 'Nord');
      expect(current(t).theme, ShepherdTheme.nord);
      await tap(t, 'Rosé Pine Dawn');
      expect(current(t).theme, ShepherdTheme.rosePineDawn);
      expect(current(t).brightness, Brightness.light);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('user@example.org'), findsOneWidget);
      expect(find.text('Rosé Pine Dawn'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(ShepherdTheme.preferenceKey), 'rose-pine-dawn');
      expect(prefs.getString('host'), isNull);
      await t.pumpWidget(const SizedBox());
      await prefs.reload();
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      expect(current(t).theme, ShepherdTheme.rosePineDawn);
      await tap(t, 'Advanced');
      await tap(t, 'Try demo session');
      final view = t.widget<TerminalView>(find.byType(TerminalView));
      expect(view.theme.background, const Color(0xfffaf4ed));
      expect(view.theme, same(current(t).terminal));
      await t.tap(find.byTooltip('Exit demo'));
      await t.pumpAndSettle();
      expect(current(t).theme, ShepherdTheme.rosePineDawn);
    },
  );

  testWidgets('all options remain reachable on a short landscape screen', (
    t,
  ) async {
    t.view.physicalSize = const Size(640, 320);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await tap(t, 'Advanced');
    await tap(t, 'Theme');
    for (final theme in ShepherdTheme.values.reversed) {
      await tap(t, theme.label);
      expect(current(t).theme, theme);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('unknown saved theme recovers without disturbing host settings', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      ShepherdTheme.preferenceKey: 'missing',
      'host': 'example.org',
    });
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    expect(current(t).theme, ShepherdTheme.rosePine);
    await tap(t, 'Advanced');
    await tap(t, 'Theme');
    await tap(t, 'Catppuccin Latte');
    expect(
      (await SharedPreferences.getInstance()).getString('host'),
      'example.org',
    );
    await t.pageBack();
    await t.pumpAndSettle();
    expect(current(t).theme, ShepherdTheme.catppuccinLatte);
    await tap(t, 'Theme');
    expect(find.text('Catppuccin Latte').hitTestable(), findsOneWidget);
  });
}
