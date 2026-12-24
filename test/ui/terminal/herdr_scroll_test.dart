import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/terminal/herdr_scroll.dart';

void main() {
  for (final keyboardOpen in [false, true]) {
    testWidgets('reports taps but not scrolls, keyboard open: $keyboardOpen', (
      t,
    ) async {
      final taps = <Offset>[];
      var scrolled = 0.0;
      var behind = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Positioned.fill(child: GestureDetector(onTap: () => behind++)),
              Positioned.fill(
                child: HerdrScroll(
                  keyboardOpen: keyboardOpen,
                  onTap: taps.add,
                  onStart: () {},
                  onScroll: (pixels, _) => scrolled += pixels,
                ),
              ),
            ],
          ),
        ),
      );
      const point = Offset(120, 300);
      await t.tapAt(point);
      await t.pumpAndSettle();
      expect(taps, [point]);
      // The terminal below keeps its taps only while the keyboard is closed.
      expect(behind, keyboardOpen ? 0 : 1);

      taps.clear();
      await t.dragFrom(point, const Offset(0, -120));
      await t.pumpAndSettle();
      expect(taps, isEmpty);
      expect(scrolled, lessThan(0));

      await t.longPressAt(point);
      await t.pumpAndSettle();
      expect(taps, isEmpty, reason: 'long press');

      final first = await t.startGesture(point);
      final second = await t.startGesture(point + const Offset(40, 0));
      await first.up();
      await second.up();
      await t.pumpAndSettle();
      expect(taps, isEmpty, reason: 'two fingers');
    });
  }
}
