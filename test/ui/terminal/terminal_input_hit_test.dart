import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/ui/terminal/terminal_input_hit.dart';
import 'package:xterm/xterm.dart';

import 'agent_screens.dart';

Terminal show(int width, List<String> rows, (int, int) cursor) {
  final terminal = Terminal()..resize(width, rows.length);
  // Herdr draws on the alternate screen.
  terminal.write('\x1b[?1049h');
  for (var y = 0; y < rows.length; y++) {
    terminal.write('\x1b[${y + 1};1H${rows[y]}');
  }
  terminal.write('\x1b[${cursor.$2 + 1};${cursor.$1 + 1}H');
  return terminal;
}

class Screen {
  Screen(AgentScreen screen)
    : rows = screen.rows,
      terminal = show(screen.width, screen.rows, screen.cursor);
  final List<String> rows;
  final Terminal terminal;

  /// The first cell of [text], moved by [dy] rows.
  CellOffset at(String text, {int after = 0, int dy = 0}) {
    for (var y = 0; y < rows.length; y++) {
      final x = rows[y].indexOf(text, after);
      if (x >= 0) return CellOffset(x, y + dy);
    }
    throw StateError('$text is not on the screen');
  }

  bool hit(CellOffset cell) => TerminalInputHit.test(terminal, cell);
}

void main() {
  test('Claude Code and Codex inputs side by side', () {
    final screen = Screen(twoPanes);
    final claude = screen.at('Try "refactor');
    final codex = screen.at('Ask Codex to do anything');
    expect(screen.hit(claude), isTrue);
    expect(screen.hit(CellOffset(20, claude.y - 1)), isTrue, reason: 'rule');
    expect(screen.hit(CellOffset(20, claude.y + 1)), isTrue, reason: 'rule');
    expect(screen.hit(codex), isTrue, reason: 'framed, cursor elsewhere');
    expect(screen.hit(CellOffset(70, codex.y - 1)), isTrue);
    expect(screen.hit(CellOffset(70, codex.y + 1)), isTrue);

    expect(screen.hit(screen.at('Claude Code v2')), isFalse);
    expect(screen.hit(screen.at('demo   Opus')), isFalse, reason: 'status');
    expect(screen.hit(const CellOffset(10, 20)), isFalse, reason: 'empty');
    expect(screen.hit(screen.at('Watch now')), isFalse, reason: 'menu');
    expect(screen.hit(screen.at('gpt-6.3-astra')), isFalse);
    expect(screen.hit(screen.at('all idle')), isFalse);
    expect(screen.hit(CellOffset(48, claude.y)), isFalse, reason: 'border');
  });

  test('wrapped two-line input in narrow panes', () {
    final screen = Screen(narrowPanes);
    final prompt = screen.at('Fix the checkout');
    for (var dy = -1; dy <= 3; dy++) {
      expect(
        screen.hit(CellOffset(5, prompt.y + dy)),
        isTrue,
        reason: 'row $dy',
      );
    }
    expect(screen.hit(screen.at('demo   Opus')), isFalse);
    expect(screen.hit(screen.at('Ask Codex to do an')), isTrue);
    expect(screen.hit(screen.at('gpt-6.3-astra xhigh')), isFalse);
    expect(screen.hit(CellOffset(5, screen.at('Watch now').y)), isFalse);
  });

  test('zoomed pane: Herdr border never frames an input', () {
    final screen = Screen(zoomedPane);
    expect(screen.hit(screen.at('and add a test')), isTrue);
    expect(screen.hit(screen.at('Fix the checkout')), isTrue);
    expect(screen.hit(const CellOffset(10, 3)), isFalse);
    expect(screen.hit(screen.at('Claude Code v2')), isFalse);
    expect(screen.hit(screen.at('auto mode on')), isFalse);
  });

  test('single pane without Herdr borders', () {
    final screen = Screen(singlePane);
    final prompt = screen.at('Fix the checkout');
    expect(screen.hit(prompt), isTrue);
    expect(screen.hit(CellOffset(30, prompt.y - 1)), isTrue);
    expect(screen.hit(CellOffset(30, prompt.y + 2)), isTrue);
    expect(screen.hit(CellOffset(30, prompt.y + 3)), isFalse);
    expect(screen.hit(const CellOffset(20, 20)), isFalse);
  });

  group('generic screens', () {
    test('a shell prompt is input where the cursor is', () {
      final terminal = show(
        30,
        ['build finished', '', 'user@host:~\$ ', ''],
        (13, 2),
      );
      bool hit(int y) => TerminalInputHit.test(terminal, CellOffset(4, y));
      expect(hit(2), isTrue);
      expect(hit(3), isTrue);
      expect(hit(0), isFalse);
      terminal.write('\x1b[?25l');
      expect(hit(2), isFalse, reason: 'hidden cursor');
    });

    test('a rounded box inside a Herdr pane', () {
      final screen = show(
        20,
        [
          '┌──────────────────┐',
          '│ notes            │',
          '│ ╭──────────────╮ │',
          '│ │ > draft      │ │',
          '│ ╰──────────────╯ │',
          '│ status           │',
          '└──────────────────┘',
        ],
        (0, 6),
      );
      bool hit(int x, int y) => TerminalInputHit.test(screen, CellOffset(x, y));
      expect(hit(8, 3), isTrue);
      expect(hit(8, 2), isTrue);
      expect(hit(8, 4), isTrue);
      expect(hit(8, 1), isFalse);
      expect(hit(8, 5), isFalse);
    });

    test('a pane that starts with an old prompt is not one input', () {
      final screen = show(
        20,
        [
          '┌──────────────────┐',
          '│❯ earlier request │',
          '│ answer           │',
          '│──────────────────│',
          '│❯ draft           │',
          '│──────────────────│',
          '└──────────────────┘',
        ],
        (0, 6),
      );
      bool hit(int y) => TerminalInputHit.test(screen, CellOffset(8, y));
      expect(hit(1), isFalse);
      expect(hit(2), isFalse);
      expect(hit(4), isTrue);
    });

    test('a menu under a rule is not an input', () {
      final screen = show(
        20,
        [
          '────────────────────',
          ' Choose an option',
          '',
          ' ❯ First',
          '   Second',
          '────────────────────',
        ],
        (0, 0),
      )..write('\x1b[?25l');
      for (var y = 0; y < 6; y++) {
        expect(TerminalInputHit.test(screen, CellOffset(4, y)), isFalse);
      }
    });
  });
}
