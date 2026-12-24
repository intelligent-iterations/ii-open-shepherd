part of 'shell_test.dart';

/// The special keys take the system keyboard's place and drive the shell.
/// The key bar holds still while one gives way to the other.
void specialKeyTests() {
  testWidgets('Special keys replace the keyboard and drive a real shell', (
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
          prefs: prefs,
        ),
      ),
    );
    final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
    List<String> lines() => term.buffer.getText().split('\n');
    await until(
      t,
      () => lines().any((l) => l.contains(r'relaysim$')),
      'shell prompt',
    );
    await t.pumpAndSettle();

    final bar = find.byType(KeyBar);
    final panel = find.byType(SpecialKeysPanel);
    final toggle = find.byType(SpecialKeysIcon);
    bool keyboardOpen() =>
        find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty;
    double barTop() => t.getRect(bar).top;
    double screenTop() => t.getRect(find.byType(TerminalView)).top;
    Future<void> settle() async {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await t.pumpAndSettle();
    }

    // Ctrl is always on the bar.
    final ctrl = find.ancestor(
      of: find.text('Ctrl'),
      matching: find.byType(KeyCap),
    );
    bool held() => t.widget<KeyCap>(ctrl).toggled!;

    /// Samples every frame until [done] and returns how far the key bar
    /// strayed from [top] on the way.
    Future<double> drift(double top, bool Function() done, String why) async {
      var most = 0.0;
      final end = DateTime.now().add(const Duration(seconds: 8));
      while (!done() && DateTime.now().isBefore(end)) {
        await t.pump(const Duration(milliseconds: 16));
        await Future<void>.delayed(const Duration(milliseconds: 8));
        final off = (barTop() - top).abs();
        if (off > most) most = off;
      }
      expect(done(), isTrue, reason: why);
      await settle();
      final off = (barTop() - top).abs();
      return off > most ? off : most;
    }

    await t.tap(find.byIcon(Icons.keyboard_rounded));
    await until(t, keyboardOpen, 'keyboard opens');
    await settle();
    final top = barTop();
    final header = screenTop();

    await t.tap(toggle);
    final swapIn = await drift(
      top,
      () => !keyboardOpen() && panel.evaluate().isNotEmpty,
      'special keys replace the keyboard',
    );
    expect(swapIn, lessThan(2), reason: 'key bar holds still');
    expect(screenTop(), header, reason: 'the header keeps its size');
    expect(find.byIcon(Icons.keyboard_rounded), findsOneWidget);

    Future<void> press(SpecialKey key) async {
      await t.tap(find.byKey(ValueKey(key)));
      await t.pump(const Duration(milliseconds: 150));
    }

    term.textInput('echo abc');
    await until(
      t,
      () => lines().any((l) => l.trimRight().endsWith('echo abc')),
      'typed command echoed',
    );
    await press(SpecialKey.backspace);
    await press(SpecialKey.left);
    term.textInput('Z');
    await press(SpecialKey.enter);
    int runs() => lines().where((l) => l.trim() == 'aZb').length;
    await until(t, () => runs() == 1, 'Backspace, Left and Return edit a line');
    await press(SpecialKey.up);
    await press(SpecialKey.enter);
    await until(t, () => runs() == 2, 'Up recalls the line');

    await t.tap(find.byIcon(Icons.keyboard_rounded));
    final swapOut = await drift(
      top,
      () => keyboardOpen() && panel.evaluate().isEmpty,
      'the keyboard icon brings the keyboard back',
    );
    expect(swapOut, lessThan(2), reason: 'key bar holds still');

    // With the keyboard up, Ctrl holds for one key and then lets go.
    term.textInput('sleep 60');
    term.keyInput(TerminalKey.enter);
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(ctrl);
    await t.pump();
    expect(held(), isTrue);
    term.textInput('c');
    await t.pump();
    expect(held(), isFalse);
    term.textInput("printf 'INT-%s\\n' OK");
    term.keyInput(TerminalKey.enter);
    await until(
      t,
      () => lines().any((l) => l.trim() == 'INT-OK'),
      'Ctrl C stops a running command',
    );
    // From the special keys, Ctrl brings the keyboard back for its key.
    term.textInput('echo tail');
    await t.tap(toggle);
    await until(t, () => !keyboardOpen(), 'special keys return');
    await settle();
    await t.tap(ctrl);
    await until(t, keyboardOpen, 'Ctrl brings the keyboard back');
    await settle();
    expect(panel, findsNothing);
    expect(held(), isTrue);
    term.textInput('a');
    term.textInput('X=1 ');
    term.keyInput(TerminalKey.enter);
    await until(
      t,
      () => lines().any((l) => l.contains('X=1 echo tail')),
      'Ctrl A moved to the start of the line',
    );

    await t.tap(find.byIcon(Icons.keyboard_hide_rounded));
    await until(t, () => !keyboardOpen(), 'keyboard closed');
    await settle();
    final low = barTop();
    await t.tap(toggle);
    await until(t, () => panel.evaluate().isNotEmpty, 'keys open on their own');
    await settle();
    expect(barTop(), closeTo(top, 2), reason: 'at the keyboard height');
    await t.tap(toggle);
    await until(t, () => panel.evaluate().isEmpty, 'toggle puts them away');
    await settle();
    expect(barTop(), closeTo(low, 1));
    expect(keyboardOpen(), isFalse);
  });
}

/// Ctrl and a typed key reach Herdr, so its prefix runs any shortcut.
void herdrPrefixTests() {
  testWidgets('Ctrl B and a typed key split and zoom a real Herdr session', (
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
      command: 'herdr --session keys-${DateTime.now().millisecondsSinceEpoch}',
    );
    final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
    final nav = find.byType(HerdrNavigation);
    HerdrTabs? layout() => nav.evaluate().isEmpty
        ? null
        : t.state<HerdrNavigationState>(nav).layout;
    Future<void> wait(bool Function() ready, String reason) =>
        until(t, ready, reason, timeout: const Duration(seconds: 18));
    await wait(() => layout()?.current?.focused != null, 'session layout');
    if (term.buffer.getText().contains('esc close')) {
      term.keyInput(TerminalKey.escape);
    }
    await t.pumpAndSettle();
    Future<void> prefix(String key) async {
      await t.tap(find.text('Ctrl'));
      await until(
        t,
        () => find.byIcon(Icons.keyboard_hide_rounded).evaluate().isNotEmpty,
        'keyboard ready for Ctrl',
      );
      term.textInput('b');
      term.textInput(key);
    }

    await prefix('v');
    await wait(() => layout()?.current?.panes.length == 2, 'split right');
    await prefix('z');
    await wait(() => layout()?.current?.zoomed == true, 'zoom');
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}
