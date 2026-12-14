part of 'shell_page.dart';

extension _ShellInput on _ShellPageState {
  Future<void> paste(String? text) async {
    if (!mounted || !live) return;
    if (text == null || text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Copy some text, then tap Paste.')),
      );
      return;
    }
    final active = connection;
    if (text.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Paste control characters?'),
          content: const Text(
            'This text includes a line break or control character that may run a command.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              style: TextButton.styleFrom(foregroundColor: Obsidian.subtle),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              style: FilledButton.styleFrom(minimumSize: const Size(88, 46)),
              child: const Text('Paste'),
            ),
          ],
        ),
      );
      if (!mounted || !live || connection != active || ok != true) return;
    }
    resetKeyboard();
    terminal.paste(text);
  }

  Future<void> handleKeyboard(MethodCall call) async {
    if (!mounted || !live || call.method != 'edit') return;
    final edit = call.arguments as Map;
    if (edit['session'] != terminalId) return;
    final key = edit['key'] as String?;
    if (key != null) {
      terminal.keyInput(TerminalKey.values.byName(key));
      return;
    }
    for (var i = 0; i < (edit['deletes'] as int); i++) {
      terminal.keyInput(TerminalKey.backspace);
    }
    final text = edit['text'] as String;
    if (text.isNotEmpty) terminal.textInput(text);
  }

  void resetKeyboard() {
    if (nativeKeyboard) {
      unawaited(
        _ShellPageState.keyboard.invokeMethod<bool>('reset', terminalId),
      );
    }
  }

  void toggleKeyboard(bool visible) {
    if (nativeKeyboard) {
      unawaited(
        _ShellPageState.keyboard.invokeMethod<bool>(
          visible ? 'hide' : 'show',
          terminalId,
        ),
      );
    } else if (visible) {
      view.currentState?.closeKeyboard();
    } else {
      view.currentState?.requestKeyboard();
    }
    if (visible) focus.unfocus();
  }
}
