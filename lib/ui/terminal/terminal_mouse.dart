import 'package:xterm/xterm.dart';

/// xterm 4 reports wheel up/down as 68/69, which sets the Shift modifier.
/// Herdr requests SGR mouse reporting and expects ordinary wheel codes 64/65.
class TerminalMouse extends TerminalMouseHandler {
  const TerminalMouse();

  @override
  String? call(TerminalMouseEvent event) {
    final report = defaultMouseHandler(event);
    if (report == null || event.state.mouseReportMode != MouseReportMode.sgr) {
      return report;
    }
    final code = switch (event.button) {
      TerminalMouseButton.wheelUp => 64,
      TerminalMouseButton.wheelDown => 65,
      _ => null,
    };
    if (code == null) return report;
    return '\x1b[<$code;${event.position.x + 1};${event.position.y + 1}M';
  }
}
