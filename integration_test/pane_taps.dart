part of 'shell_test.dart';

/// Taps on Herdr panes travel as clicks. A tap on an input also opens the
/// keyboard, and while typing only a tap on an input moves the focus.
void paneTapTests() {
  testWidgets('Taps click Herdr panes and open the keyboard on an input', (
    t,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(endpoint.pinKey, pin);
    await t.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildRelayTheme(),
        home: ShellPage(
          endpoint: endpoint,
          secret: password,
          keyText: null,
          herdr: true,
          prefs: prefs,
        ),
      ),
    );
    await launchHerdrFromShell(
      t,
      command: 'herdr --session taps-${DateTime.now().millisecondsSinceEpoch}',
    );
    final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
    await until(
      t,
      () =>
          term.isUsingAltBuffer &&
          find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty,
      'mobile Herdr controls attached',
    );
    if (term.buffer.getText().contains('esc close')) {
      term.keyInput(TerminalKey.escape);
    }
    await until(
      t,
      () => term.buffer.getText().contains(r'relaysim$'),
      'fixture shell ready',
    );
    // Split below without moving focus, then draw a generic framed input in
    // the top pane at its new width, the way agent CLIs frame their prompt.
    term.textInput(
      r""" herdr pane split --direction down --no-focus >/dev/null && sleep 1 && clear && python3 -c "import shutil; r='\u2500'*(shutil.get_terminal_size().columns-1); print('\n'+r+'\n> draft\n'+r)" """,
    );
    term.keyInput(TerminalKey.enter);

    List<String> rows() => [
      for (var y = 0; y < term.viewHeight; y++)
        term.buffer.lines[y + term.buffer.scrollBack].getText(),
    ];
    // Rows move whenever the keyboard resizes the terminal, so look them up
    // before every tap. Herdr boxes each pane; the lower box starts with the
    // last top-left corner.
    final framed = RegExp('^\u2502> draft *\u2502\$');
    int draft() => rows().indexWhere(framed.hasMatch);
    int lower() => rows().lastIndexWhere((r) => r.startsWith('\u250c'));
    // Two rows under the lower pane's prompt: no frame and no cursor nearby.
    int blank() {
      final y = lower() + 3;
      expect(rows()[y].replaceAll(RegExp('[\u2502 ]'), ''), isEmpty);
      return y;
    }

    await until(
      t,
      () => draft() > 0 && lower() > draft(),
      'framed input above a second pane',
    );
    await t.pumpAndSettle();

    Future<void> tap(int x, int Function() y) async {
      final render = t
          .state<TerminalViewState>(find.byType(TerminalView))
          .renderTerminal;
      final size = render.cellSize;
      final at = render.getOffset(CellOffset(x, y()));
      await t.tapAt(
        render.localToGlobal(at + Offset(size.width / 2, size.height / 2)),
      );
      await t.pump(const Duration(milliseconds: 400));
    }

    bool upperFocused() => term.buffer.cursorY < lower();
    bool keyboardOpen() =>
        find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty;
    Future<void> settle() async {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await t.pumpAndSettle();
    }

    expect(upperFocused(), isTrue);
    expect(keyboardOpen(), isFalse);

    await tap(8, blank);
    await until(t, () => !upperFocused(), 'tap clicks the lower pane');
    await settle();
    expect(keyboardOpen(), isFalse, reason: 'not an input');

    await tap(4, draft);
    await until(t, keyboardOpen, 'tap on the input opens the keyboard');
    await until(t, upperFocused, 'and focuses its pane');
    await settle();

    await tap(8, blank);
    await until(t, () => !keyboardOpen(), 'other taps close the keyboard');
    await settle();
    expect(upperFocused(), isTrue, reason: 'closing tap is not a click');

    await tap(8, blank);
    await until(t, () => !upperFocused(), 'lower pane focused again');
    await t.tap(find.byIcon(Icons.keyboard_rounded));
    await until(t, keyboardOpen, 'key bar opens the keyboard');
    await settle();
    await tap(4, draft);
    await until(t, upperFocused, 'while typing, a tap on an input clicks');
    expect(keyboardOpen(), isTrue, reason: 'and the keyboard stays');

    term.textInput(' printf TYPED-%s HERE');
    term.keyInput(TerminalKey.enter);
    int typed() => rows().indexWhere((r) => r.contains('TYPED-HERE'));
    await until(t, () => typed() > 0, 'typing reaches the tapped pane');
    expect(typed(), lessThan(lower()));
    await t.tap(find.byIcon(Icons.keyboard_hide_rounded));
    await until(t, () => !keyboardOpen(), 'keyboard closed after the test');
  });
}
