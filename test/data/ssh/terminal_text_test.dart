import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/terminal_text.dart';
import 'package:xterm/xterm.dart';

void main() {
  test('decode split UTF-8 from native SSH byte streams', () async {
    final data = Stream<Uint8List>.fromIterable([
      Uint8List.fromList([0xe2, 0x98]),
      Uint8List.fromList([0x83, 0xff]),
    ]);
    expect(await terminalText(data).join(), '☃�');
  });

  test(
    'Kitty commands cannot write through the terminal or move its cursor',
    () async {
      const controls =
          '\x1b_Ga=d,d=I,i=7,q=2\x1b\\'
          '\x1b_Ga=t,t=d,f=32,s=1,v=1,i=7,m=1;AAAA\x1b\\'
          '\x1b_Gm=0;AA==\x1b\\'
          '\x1b_Ga=p,i=7,c=1,r=1,C=1,q=2\x1b\\';
      final terminal = Terminal();
      terminal.resize(24, 4);
      final input = utf8.encode('Ready: ${controls}next');
      await terminalText(Stream.fromIterable([input])).forEach(terminal.write);

      expect(terminal.buffer.lines[0].getText().trimRight(), 'Ready: next');
      expect(terminal.buffer.cursorX, 11);
      expect(terminal.buffer.cursorY, 0);
    },
  );

  test(
    'graphics split at any SSH byte preserve adjacent UTF-8, color and OSC',
    () async {
      const before = '\x1b]0;status\x1b\\\x1b[32m☃';
      const after = '✓\x1b[0m\r\n';
      const image = '\x1b_Gf=32,s=1,v=1;AAAAAA==\x1b\\';
      final bytes = utf8.encode('$before$image$image$after');
      for (var cut = 0; cut <= bytes.length; cut++) {
        final parts = Stream.fromIterable([
          bytes.sublist(0, cut),
          bytes.sublist(cut),
        ]);
        expect(
          await terminalText(parts).join(),
          '$before$after',
          reason: 'byte $cut',
        );
      }
      final singles = Stream.fromIterable(bytes.map((byte) => [byte]));
      expect(await terminalText(singles).join(), '$before$after');
    },
  );

  test('long image transfers stay out of the text stream', () async {
    final block = 'A' * 4096;
    final input = Stream.fromIterable(
      [
        'start\x1b_Ga=t,m=1;',
        block,
        '\x1b\\',
        for (var i = 0; i < 64; i++) '\x1b_Gm=1;$block\x1b\\',
        '\x1b_Gm=0;AA==\x1b\\end',
      ].map(utf8.encode),
    );
    expect(await terminalText(input).toList(), ['start', 'end']);
  });

  test(
    'incomplete graphics recover at a redraw, line break or stream end',
    () async {
      const image = '\x1b_Ga=t;AAAA';
      const redraw = '\x1b[2J\x1b[H';
      final input = Stream.fromIterable(
        ['one$image', '${redraw}two$image', '\r\nthree$image'].map(utf8.encode),
      );
      expect(await terminalText(input).join(), 'one${redraw}two\r\nthree');
      const plain = 'Ga=p and AA== are ordinary text.\x1b[0m\x1b_';
      expect(
        await terminalText(Stream.value(utf8.encode(plain))).join(),
        plain,
      );
    },
  );
}
