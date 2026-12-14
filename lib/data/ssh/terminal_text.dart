import 'dart:convert';

const _kitty = '\x1b_G';
final _nonPrintable = RegExp(r'[^\x20-\x7e]');

/// xterm.dart consumes ESC _ but prints the rest of a Kitty graphics command.
/// Drop those commands before they can overwrite text or advance the cursor.
/// Each SSH stream keeps at most a two-character prefix between reads.
Stream<String> terminalText(Stream<List<int>> bytes) async* {
  final decoded = bytes.cast<List<int>>().transform(
    const Utf8Decoder(allowMalformed: true),
  );
  var pending = '';
  var inGraphics = false;
  await for (final chunk in decoded) {
    final text = pending.isEmpty ? chunk : pending + chunk;
    pending = '';
    var offset = 0;

    while (offset < text.length) {
      if (inGraphics) {
        // Headers and base64 data are printable ASCII. A new escape or line
        // break also lets the terminal recover from an interrupted command.
        final end = text.indexOf(_nonPrintable, offset);
        if (end < 0) break;
        if (text.endsWith('\x1b') && end == text.length - 1) {
          pending = '\x1b';
          break;
        }
        inGraphics = false;
        offset = text.startsWith('\x1b\\', end) ? end + 2 : end;
        continue;
      }

      final start = text.indexOf(_kitty, offset);
      if (start < 0) {
        if (text.endsWith('\x1b_')) {
          pending = '\x1b_';
        } else if (text.endsWith('\x1b')) {
          pending = '\x1b';
        }
        final end = text.length - pending.length;
        if (end > offset) yield text.substring(offset, end);
        break;
      }
      if (start > offset) yield text.substring(offset, start);
      inGraphics = true;
      offset = start + _kitty.length;
    }
  }
  if (!inGraphics && pending.isNotEmpty) yield pending;
}
