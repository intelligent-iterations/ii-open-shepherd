import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../herdr/herdr_navigation.dart';

/// A wider real terminal gives Herdr more columns. Keep the header, key bar
/// and keyboard in phone coordinates while the entire terminal pans as one.
class TerminalViewport extends StatefulWidget {
  const TerminalViewport({super.key, required this.tab, required this.child});
  final HerdrTab? tab;
  final Widget child;

  @override
  TerminalViewportState createState() => TerminalViewportState();
}

class TerminalViewportState extends State<TerminalViewport> {
  final scroll = ScrollController(keepScrollOffset: false);
  (String?, String?, int, double)? lastFocus;

  // Selecting a pane or opening a notification should reveal its target even
  // when we only panned away and Herdr's focused pane never actually changed.
  void revealFocused() => setState(() => lastFocus = null);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final tab = widget.tab;
      final pane = tab?.focused;
      final count = tab == null || tab.zoomed
          ? 1
          : tab.columns.clamp(1, tab.panes.isEmpty ? 1 : tab.panes.length);
      final width = box.maxWidth;
      final virtualWidth = count == 1
          ? width
          : (count * width.clamp(360.0, 540.0)).clamp(width, width * 4);
      final signature = (tab?.id, pane?.id, count, width);
      if (signature != lastFocus) {
        lastFocus = signature;
        final selected = tab?.panes.indexWhere((p) => p.active) ?? -1;
        final center =
            pane?.center ??
            (selected < 0 ? 0.0 : (selected + .5) / tab!.panes.length);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !scroll.hasClients || lastFocus != signature) return;
          final offset = (virtualWidth * center - width / 2).clamp(
            0.0,
            scroll.position.maxScrollExtent,
          );
          scroll.jumpTo(offset);
        });
      }
      final wide = virtualWidth > width;
      return RawScrollbar(
        controller: scroll,
        thumbVisibility: wide,
        thickness: 4,
        radius: const Radius.circular(3),
        thumbColor: context.colors.accent,
        notificationPredicate: (n) =>
            n.depth == 0 && n.metrics.axis == Axis.horizontal,
        child: SingleChildScrollView(
          key: const ValueKey('terminal-horizontal'),
          controller: scroll,
          scrollDirection: Axis.horizontal,
          physics: wide
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          child: SizedBox(
            width: virtualWidth.toDouble(),
            height: box.maxHeight,
            child: widget.child,
          ),
        ),
      );
    },
  );
}
