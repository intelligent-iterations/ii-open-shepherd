import 'dart:math';

import 'package:xterm/xterm.dart';

/// Decides whether a tap on a full-screen terminal app lands on its text input.
///
/// Agent CLIs such as Claude Code and Codex draw their prompt as a row that
/// starts with a prompt mark between two horizontal rules, and they keep the
/// visible cursor in it. A shell shows its cursor at the prompt. Herdr boxes
/// each pane when it shows more than one, so every search stays between the
/// side borders around the tapped cell.
abstract final class TerminalInputHit {
  /// The most rows an input box may span, including both rules.
  static const maxBoxRows = 14;

  static bool test(Terminal terminal, CellOffset cell) {
    final buffer = terminal.buffer;
    final rows = terminal.viewHeight;
    final row = cell.y - buffer.scrollBack;
    if (row < 0 || row >= rows || cell.x < 0) return false;
    final span = _Span.around(buffer.lines[cell.y], cell.x, terminal.viewWidth);
    if (span == null) return false;
    if (terminal.cursorVisibleMode &&
        (buffer.cursorY - row).abs() <= 1 &&
        buffer.cursorX >= span.start &&
        buffer.cursorX < span.end) {
      return true;
    }
    String text(int y) => span.text(buffer.lines[y + buffer.scrollBack]);
    bool rule(int y) => span.isRule(buffer.lines[y + buffer.scrollBack]);
    final lowest = max(0, row - maxBoxRows + 1);
    for (var top = row; top >= lowest; top--) {
      if (top + 2 >= rows || !rule(top) || !_isPrompt(text(top + 1))) continue;
      final last = min(rows - 1, top + maxBoxRows - 1);
      for (var bottom = top + 2; bottom <= last; bottom++) {
        if (rule(bottom)) return row <= bottom;
      }
      return false;
    }
    return false;
  }

  // Prompt marks: U+276F (Claude Code), U+203A (Codex), > and U+00BB.
  static final _prompt = RegExp('^[\u276f\u203a>\u00bb](?:\\s|\$)');

  static bool _isPrompt(String text) =>
      _prompt.hasMatch(text.replaceFirst(_Span.leadingSide, ''));
}

class _Span {
  _Span(this.start, this.end);
  final int start, end;

  static const _sides = {0x2502, 0x2503, 0x2551}; // │ ┃ ║
  static const _herdrCorners = {0x250c, 0x2514}; // ┌ └
  static const _corners = '\u256d\u256e\u2570\u256f\u250c\u2510\u2514\u2518';
  static final leadingSide = RegExp('^[\\s\u2502\u2503\u2551]*');
  static final _rule = RegExp(
    '^[$_corners]?[\u2500\u2501\u2550\u254c\u2504]+[$_corners]?\$',
  );

  /// The columns between the nearest side borders, or null on a border.
  static _Span? around(BufferLine line, int column, int width) {
    if (column >= width || _sides.contains(line.getCodePoint(column))) {
      return null;
    }
    var start = column, end = column + 1;
    while (start > 0 && !_sides.contains(line.getCodePoint(start - 1))) {
      start--;
    }
    while (end < width && !_sides.contains(line.getCodePoint(end))) {
      end++;
    }
    return _Span(start, end);
  }

  String text(BufferLine line) => line.getText(start, end);

  /// A horizontal rule filling most of the span. Herdr's own pane borders
  /// start at a square corner outside the span and never frame an input.
  bool isRule(BufferLine line) {
    if (start > 0 && _herdrCorners.contains(line.getCodePoint(start - 1))) {
      return false;
    }
    final rule = text(line).trim();
    return rule.length >= max(4, (end - start) * 0.6) && _rule.hasMatch(rule);
  }
}
