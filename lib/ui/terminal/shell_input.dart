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
              style: TextButton.styleFrom(
                foregroundColor: context.colors.subtle,
              ),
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

  /// Saves each copied image on the host, then pastes its path into the pane.
  /// Agents such as Codex and Claude Code attach an image from a pasted path.
  Future<void> pasteImages(List<PastedImage> images) async {
    final active = connection;
    if (!mounted || !live || active == null || sendingImages) return;
    final messenger = ScaffoldMessenger.of(context);
    if (images.isEmpty) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not read the image.')),
      );
      return;
    }
    final batch = images.take(ImageUpload.maxImages).toList();
    sendingImages = true;
    // Queued behind another message, this one would show after the send and
    // stay for its full duration, so earlier messages are cleared first.
    messenger
      ..clearSnackBars()
      ..removeCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          batch.length == 1
              ? 'Sending image\u2026'
              : 'Sending ${batch.length} images\u2026',
        ),
        duration: const Duration(minutes: 10),
      ),
    );
    String? failure;
    try {
      for (final image in batch) {
        final path = await active.uploadImage(image.bytes, image.type);
        if (!mounted || !live || connection != active) break;
        resetKeyboard();
        terminal.paste(ImageUpload.pasteText(path));
      }
    } on ConnectionFailure catch (error) {
      failure = error.message;
    } on Object {
      failure = 'Could not send the image.';
    } finally {
      sendingImages = false;
      messenger.hideCurrentSnackBar();
    }
    if (failure != null && mounted) {
      messenger.showSnackBar(SnackBar(content: Text(failure)));
    }
  }

  /// Opens the photo library and sends the chosen photos like pasted images.
  /// The keyboard closes while the picker is open and then comes back.
  Future<void> pickImages(bool keyboardOpen) async {
    if (!mounted || !live || sendingImages) return;
    if (keyboardOpen) toggleKeyboard(true);
    final List<PastedImage>? images;
    try {
      images = await PhotoLibrary.pick();
    } on PlatformException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open your photos.')),
        );
      }
      return;
    } finally {
      if (keyboardOpen && mounted && live) toggleKeyboard(false);
    }
    if (images != null) await pasteImages(images);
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

  /// A tap on a Herdr pane is a click, and a tap on an input also types there.
  /// With the keyboard closed, xterm has already reported the click. With it
  /// open, the pane is covered, so only a tap on an input is sent through and
  /// any other tap closes the keyboard.
  void tapTerminal(Offset position, bool keyboardOpen) {
    final render = view.currentState?.renderTerminal;
    if (render == null || !live) return;
    final cell = render.getCellOffset(render.globalToLocal(position));
    final input =
        herdrSession != null &&
        terminal.isUsingAltBuffer &&
        TerminalInputHit.test(terminal, cell);
    if (!keyboardOpen) {
      // The special keys stay up: the click already moved the focus.
      if (input && !keys.open) toggleKeyboard(false);
      return;
    }
    if (!input) {
      toggleKeyboard(true);
      return;
    }
    // The tap can move typing to another pane, so start a fresh edit there.
    resetKeyboard();
    for (final state in const [
      TerminalMouseButtonState.down,
      TerminalMouseButtonState.up,
    ]) {
      terminal.mouseInput(TerminalMouseButton.left, state, cell);
    }
  }

  void resetKeyboard() {
    if (nativeKeyboard) {
      unawaited(
        _ShellPageState.keyboard.invokeMethod<bool>('reset', terminalId),
      );
    }
  }

  /// Hides the keyboard while [visible], else shows it. Either way the
  /// special keys make way.
  void toggleKeyboard(bool visible) {
    if (visible) {
      keys.close();
    } else {
      keys.handOff();
    }
    systemKeyboard(!visible);
  }

  /// Puts the special keys where the system keyboard sits, or away again.
  void toggleSpecialKeys(bool keyboardOpen) {
    if (keys.open) return keys.close();
    keys.show();
    if (keyboardOpen) systemKeyboard(false);
  }

  void systemKeyboard(bool show) {
    if (nativeKeyboard) {
      unawaited(
        _ShellPageState.keyboard.invokeMethod<bool>(
          show ? 'show' : 'hide',
          show
              ? {
                  'owner': terminalId,
                  'light': context.colors.brightness == Brightness.light,
                }
              : terminalId,
        ),
      );
    } else if (show) {
      view.currentState?.requestKeyboard();
    } else {
      view.currentState?.closeKeyboard();
    }
    if (!show) focus.unfocus();
  }
}
