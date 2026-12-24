import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

/// Routes touch scrolling to the remote pane, which owns Herdr's scrollback,
/// and reports each tap with its position.
class HerdrScroll extends StatefulWidget {
  const HerdrScroll({
    super.key,
    required this.onScroll,
    required this.onStart,
    required this.keyboardOpen,
    required this.onTap,
  });
  final void Function(double pixels, Offset anchor) onScroll;
  final bool keyboardOpen;
  final VoidCallback onStart;

  /// A short touch that did not move, at its global position.
  final void Function(Offset position) onTap;
  @override
  State<HerdrScroll> createState() => _HerdrScrollState();
}

class _HerdrScrollState extends State<HerdrScroll>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController coast;
  Offset anchor = Offset.zero;
  double last = 0;
  bool coasting = false;
  // The pointer that may still become a tap. Watched outside the gesture
  // arena, so xterm keeps its own taps, clicks and selections.
  ({int pointer, Offset start})? touch;
  final pressed = <int>{};
  Timer? holding;

  void touchDown(PointerDownEvent event) {
    stop();
    pressed.add(event.pointer);
    // A second finger makes this a pinch or a scroll, never a tap.
    touch = pressed.length == 1
        ? (pointer: event.pointer, start: event.position)
        : null;
    // Holding longer makes it a press, which selects text in xterm.
    holding?.cancel();
    holding = Timer(kLongPressTimeout, () => touch = null);
  }

  void touchMove(PointerMoveEvent event) {
    final current = touch;
    if (current?.pointer == event.pointer &&
        (event.position - current!.start).distance > kTouchSlop) {
      touch = null;
    }
  }

  void touchUp(PointerUpEvent event) {
    pressed.remove(event.pointer);
    final current = touch;
    touch = null;
    holding?.cancel();
    if (current?.pointer == event.pointer &&
        (event.position - current!.start).distance <= kTouchSlop) {
      widget.onTap(event.position);
    }
  }

  void stop() {
    coasting = false;
    coast.stop();
  }

  void pointerEvent(PointerEvent event) {
    if (coasting && event is PointerDownEvent) stop();
  }

  void tick() {
    if (!coasting) return;
    final delta = coast.value - last;
    last = coast.value;
    widget.onScroll(delta, anchor);
  }

  @override
  void initState() {
    super.initState();
    coast = AnimationController.unbounded(vsync: this)..addListener(tick);
    WidgetsBinding.instance.addObserver(this);
    GestureBinding.instance.pointerRouter.addGlobalRoute(pointerEvent);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) stop();
  }

  @override
  void dispose() {
    holding?.cancel();
    GestureBinding.instance.pointerRouter.removeGlobalRoute(pointerEvent);
    WidgetsBinding.instance.removeObserver(this);
    coast.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: touchDown,
    onPointerMove: touchMove,
    onPointerUp: touchUp,
    onPointerCancel: (event) {
      pressed.remove(event.pointer);
      touch = null;
    },
    child: GestureDetector(
      excludeFromSemantics: true,
      // Let taps and selections reach xterm when the software keyboard is
      // closed. While typing, taps stay here and onTap decides what they do.
      behavior: widget.keyboardOpen
          ? HitTestBehavior.opaque
          : HitTestBehavior.translucent,
      onVerticalDragStart: (d) {
        widget.onStart();
        anchor = d.globalPosition;
      },
      onVerticalDragUpdate: (d) => widget.onScroll(d.delta.dy, anchor),
      onVerticalDragEnd: (d) {
        final velocity = (d.primaryVelocity ?? 0)
            .clamp(-1800.0, 1800.0)
            .toDouble();
        if (velocity.abs() < 160 || MediaQuery.disableAnimationsOf(context)) {
          return;
        }
        last = 0;
        coasting = true;
        coast.animateWith(
          FrictionSimulation(
            .002,
            0,
            velocity,
            tolerance: const Tolerance(velocity: 32),
          ),
        );
      },
      onVerticalDragCancel: stop,
    ),
  );
}
