import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/terminal/special_keys.dart';
import 'package:ii_open_shepherd/ui/terminal/special_keys_controller.dart';
import 'package:ii_open_shepherd/ui/terminal/terminal_keyboard.dart';
import 'package:xterm/xterm.dart';

void main() {
  test('each special key sends its terminal sequence', () {
    final sent = <String>[];
    final terminal = Terminal(onOutput: sent.add);
    for (final key in SpecialKey.values) {
      sendSpecialKey(terminal, key);
    }
    expect(sent, [
      '\x1b',
      '\t',
      '\x7f',
      '\x1b[D',
      '\x1b[A',
      '\x1b[C',
      '\x1b[Z',
      '\x1b[B',
      '\r',
    ]);
  });

  testWidgets('the panel is a 3 by 3 grid with the arrows as an inverted T', (
    t,
  ) async {
    final pressed = <SpecialKey>[];
    await t.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.bottomCenter,
          child: SizedBox(
            width: 402,
            height: 336,
            child: SpecialKeysPanel(onKey: pressed.add, bottomPadding: 34),
          ),
        ),
      ),
    );
    Rect at(SpecialKey key) => t.getRect(find.byKey(ValueKey(key)));
    expect(SpecialKey.rows.expand((r) => r), SpecialKey.values);
    for (final row in SpecialKey.rows) {
      expect(row.map((k) => at(k).top).toSet(), hasLength(1));
      expect(at(row[0]).left, lessThan(at(row[1]).left));
      expect(at(row[1]).left, lessThan(at(row[2]).left));
    }
    expect(at(SpecialKey.up).center.dx, at(SpecialKey.down).center.dx);
    expect(at(SpecialKey.left).top, at(SpecialKey.up).top);
    expect(
      at(SpecialKey.down).top,
      greaterThanOrEqualTo(at(SpecialKey.up).bottom),
    );
    // Clear of the home indicator.
    expect(at(SpecialKey.enter).bottom, lessThanOrEqualTo(600 - 34));

    for (final key in SpecialKey.values) {
      await t.tap(find.byKey(ValueKey(key)));
    }
    expect(pressed, SpecialKey.values);
    expect(find.text('Esc'), findsOneWidget);
    expect(find.text('\u21e7 Tab'), findsOneWidget);
  });

  testWidgets('holding an arrow repeats it', (t) async {
    final pressed = <SpecialKey>[];
    await t.pumpWidget(MaterialApp(home: SpecialKeysPanel(onKey: pressed.add)));
    final gesture = await t.startGesture(
      t.getCenter(find.byKey(const ValueKey(SpecialKey.down))),
    );
    await t.pump(kLongPressTimeout + const Duration(milliseconds: 10));
    await t.pump(const Duration(milliseconds: 300));
    await gesture.up();
    await t.pump(const Duration(milliseconds: 300));
    expect(pressed.length, greaterThan(3));
    expect(pressed.toSet(), {SpecialKey.down});
  });

  group('SpecialKeysController', () {
    const phone = Size(402, 874);

    test('estimates a phone keyboard before one has been seen', () {
      final keys = SpecialKeysController();
      expect(keys.keyboardHeight(phone), closeTo(336, 1));
      expect(keys.keyboardHeight(const Size(874, 402)), closeTo(209, 1));
    });

    test('keeps the keyboard height once it stops rising', () {
      final keys = SpecialKeysController();
      for (final inset in <double>[0, 120, 250, 340]) {
        keys.observe(inset, landscape: false);
      }
      expect(keys.keyboardHeight(phone), closeTo(336, 1), reason: 'rising');
      keys.observe(340, landscape: false);
      expect(keys.keyboardHeight(phone), 340);
      for (final inset in <double>[200, 0]) {
        keys.observe(inset, landscape: false);
      }
      expect(keys.keyboardHeight(phone), 340, reason: 'falling is ignored');
    });

    test('fills the room the keyboard leaves, so the key bar holds still', () {
      final keys = SpecialKeysController()
        ..observe(340, landscape: false)
        ..observe(340, landscape: false);
      expect(keys.room(phone, 0), 0, reason: 'closed');
      keys.show();
      for (final inset in <double>[340, 200, 0]) {
        expect(inset + keys.room(phone, inset), 340);
      }
    });

    test('hands its room over while the keyboard rises, then closes', () async {
      var changes = 0;
      final keys =
          SpecialKeysController(handoff: const Duration(milliseconds: 20))
            ..observe(340, landscape: false)
            ..observe(340, landscape: false)
            ..observe(0, landscape: false)
            ..addListener(() => changes++)
            ..show();
      keys.handOff();
      expect(keys.open, isFalse);
      expect(keys.shown, isTrue);
      expect(keys.room(phone, 140), 200);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(keys.shown, isFalse);
      expect(changes, 3);
    });

    test('notices a keyboard that rises while the panel is open', () {
      final keys = SpecialKeysController()..show();
      expect(keys.observe(0, landscape: false), isFalse);
      expect(keys.observe(80, landscape: false), isTrue);
      keys.close();
      expect(keys.observe(160, landscape: false), isFalse);
    });

    test('close ends a handoff at once', () {
      final keys = SpecialKeysController()
        ..show()
        ..handOff()
        ..close();
      expect(keys.shown, isFalse);
      keys.dispose();
    });
  });

  testWidgets('the key bar toggles the special keys and the keyboard', (
    t,
  ) async {
    var special = 0, keyboard = 0, control = 0;
    Future<void> bar({required bool open, required bool visible}) =>
        t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: KeyBar(
                  height: 54,
                  ctrl: false,
                  keyboardVisible: visible,
                  specialKeys: open,
                  onCtrl: () => control++,
                  onPaste: (_) {},
                  onImages: (_) {},
                  onPickImages: () {},
                  onSpecialKeys: () => special++,
                  onToggleKeyboard: () => keyboard++,
                ),
              ),
            ),
          ),
        );

    final semantics = t.ensureSemantics();
    await bar(open: false, visible: true);
    expect(find.byType(SpecialKeysIcon), findsOneWidget);
    // One plain keyboard glyph, so the special keys stay distinguishable.
    expect(find.byIcon(Icons.keyboard_rounded), findsNothing);
    expect(find.byIcon(Icons.keyboard_hide_rounded), findsOneWidget);
    expect(
      t.getSemantics(find.bySemanticsLabel('Special keys')),
      matchesSemantics(
        label: 'Special keys',
        isButton: true,
        hasToggledState: true,
        hasTapAction: true,
      ),
    );
    await t.tap(find.byType(SpecialKeysIcon));
    expect(special, 1);
    // Only Ctrl sits beside the toggles. The panel has every other key.
    expect(find.byType(Scrollable), findsNothing);
    expect(find.byType(KeyCap), findsNWidgets(4));
    await t.tap(find.text('Ctrl'));
    expect(control, 1);

    await bar(open: true, visible: false);
    expect(find.byIcon(Icons.keyboard_rounded), findsOneWidget);
    expect(
      t.getSemantics(find.bySemanticsLabel('Special keys')),
      matchesSemantics(
        label: 'Special keys',
        isButton: true,
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
      ),
    );
    await t.tap(find.byIcon(Icons.keyboard_rounded));
    expect(keyboard, 1);
    semantics.dispose();
  });
}
