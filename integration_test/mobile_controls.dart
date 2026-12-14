part of 'shell_test.dart';

void mobileControlTests() {
  testWidgets(
    'Manage a real Herdr workspace, tab and split and review output',
    (t) async {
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
        command:
            'herdr --session mobile-${DateTime.now().millisecondsSinceEpoch}',
      );
      final terminal = t
          .widget<TerminalView>(find.byType(TerminalView))
          .terminal;
      final nav = find.byType(HerdrNavigation);
      HerdrTabs? layout() => nav.evaluate().isEmpty
          ? null
          : t.state<HerdrNavigationState>(nav).layout;
      Future<void> wait(bool Function() ready, String reason) =>
          until(t, ready, reason, timeout: const Duration(seconds: 18));
      Future<void> tap(Finder finder) async {
        await wait(() => finder.evaluate().isNotEmpty, 'waiting for $finder');
        await t.ensureVisible(finder.first);
        await t.pumpAndSettle();
        await t.tap(finder.first);
        await t.pumpAndSettle();
      }

      Future<void> picker() async {
        await tap(find.byTooltip('Browse Herdr tabs'));
        await wait(
          () => find.byTooltip('New workspace').evaluate().isNotEmpty,
          'picker loaded',
        );
      }

      Future<void> mobileTabs({bool panes = false}) async {
        await picker();
        await tap(find.widgetWithText(ListTile, 'Mobile'));
        if (panes) await tap(find.byTooltip('Show panes · Output'));
      }

      Future<void> name(String value) async {
        await t.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          value,
        );
        await tap(find.widgetWithText(FilledButton, 'Save'));
      }

      Future<void> paneActions(String id) =>
          tap(find.byTooltip('Pane actions · $id'));
      Future<void> tabActions(String label) =>
          tap(find.byTooltip('Tab actions · $label'));
      Future<void> workspaceActions(String label) =>
          tap(find.byTooltip('Workspace actions · $label'));
      Future<void> close(String kind) async {
        await tap(find.text('Close $kind'));
        await tap(find.widgetWithText(TextButton, 'Close'));
      }

      await until(
        t,
        () => terminal.isUsingAltBuffer && nav.evaluate().isNotEmpty,
        'mobile controls attached',
      );
      if (terminal.buffer.getText().contains('esc close')) {
        terminal.keyInput(TerminalKey.escape);
      }
      await until(
        t,
        () => layout()?.current?.focused != null,
        'real layout with pane IDs',
      );
      final baseWidth = terminal.viewWidth;
      final original = layout()!.active;
      await picker();
      await tap(find.byTooltip('New workspace'));
      await name('Studio');
      await wait(
        () => layout()?.current?.workspace == 'Studio',
        'new workspace focused',
      );
      await picker();
      await workspaceActions('Studio');
      await tap(find.text('Rename workspace'));
      await name('Mobile');
      await wait(
        () => layout()?.current?.workspace == 'Mobile',
        'renamed workspace',
      );
      await tap(find.widgetWithText(ListTile, 'Mobile'));
      await tap(find.byTooltip('New tab'));
      await name('Logs');
      await wait(() => layout()?.current?.label == 'Logs', 'new tab focused');
      await mobileTabs();
      await tabActions('Logs');
      await tap(find.text('Rename tab'));
      await name('Output');
      await wait(() => layout()?.current?.label == 'Output', 'renamed tab');
      await tap(find.byTooltip('Show panes · Output'));
      final first = layout()!.current!.focused!.id;
      await paneActions(first);
      await tap(find.text('Rename pane'));
      await name('Left');
      await wait(
        () => layout()?.current?.focused?.label == 'Left',
        'renamed pane',
      );
      await paneActions(first);
      await tap(find.text('Split right'));
      await wait(
        () =>
            layout()?.current?.panes.length == 2 &&
            terminal.viewWidth > baseWidth * 1.65,
        'wider terminal after split',
      );
      final second = layout()!.current!.focused!.id;
      expect(second, isNot(first));
      await wait(
        () => terminal.buffer.getText().contains(r'relaysim$'),
        'shell prompt after split',
      );
      terminal.textInput(
        ' for i in {1..80}; do echo ROW-\$i; done; printf "READER-%s\\n" READY',
      );
      terminal.keyInput(TerminalKey.enter);
      await wait(
        () => terminal.buffer.getText().contains('READER-READY'),
        'second pane printed output',
      );

      final viewport = find.byKey(const ValueKey('terminal-horizontal'));
      final scroll = t.widget<SingleChildScrollView>(viewport).controller!;
      await wait(
        () => scroll.hasClients && scroll.position.maxScrollExtent > 100,
        'horizontal scroll extent',
      );
      final before = scroll.offset;
      await t.drag(viewport, Offset(before > 100 ? 220 : -220, 0));
      await t.pumpAndSettle();
      expect((scroll.offset - before).abs(), greaterThan(70));
      expect(layout()!.current!.focused!.id, second);
      final rightLabel = layout()!.current!.focused!.label;
      await mobileTabs(panes: true);
      await tap(find.text(rightLabel));
      await wait(
        () => (scroll.offset - before).abs() < 12,
        'reveal focused pane',
      );
      await mobileTabs(panes: true);
      await tap(find.text('Left'));
      await wait(
        () =>
            layout()?.current?.focused?.id == first &&
            scroll.offset < before / 2,
        'switch focus to the left pane',
      );
      await mobileTabs(panes: true);
      await paneActions(second);
      await tap(find.text('Review output').last);
      final history = find.byKey(const ValueKey('pane-history'));
      await wait(() => history.evaluate().isNotEmpty, 'read output on demand');
      await wait(
        () => find.textContaining('READER-READY').evaluate().isNotEmpty,
        'read the selected pane',
      );
      final reader = t.widget<ListView>(history).controller!;
      await t.drag(history, const Offset(0, 280));
      await t.pumpAndSettle();
      expect(reader.offset, greaterThan(0));
      await tap(find.text('Latest'));
      expect(reader.offset, closeTo(0, 1));
      await tap(find.byTooltip('Close reader'));
      expect(layout()?.current?.focused?.id, first);
      await tap(find.text(rightLabel));
      await wait(
        () => layout()?.current?.focused?.id == second,
        'switch to right pane',
      );
      await mobileTabs(panes: true);
      await paneActions(second);
      await tap(find.text('Zoom pane'));
      await wait(
        () =>
            layout()?.current?.zoomed == true &&
            terminal.viewWidth == baseWidth,
        'zoom fits phone',
      );
      await mobileTabs(panes: true);
      await paneActions(second);
      await tap(find.text('Show all panes'));
      await wait(
        () =>
            layout()?.current?.zoomed == false &&
            terminal.viewWidth > baseWidth,
        'unzoom widens terminal',
      );
      await mobileTabs(panes: true);
      await paneActions(second);
      await close('pane');
      await wait(
        () =>
            layout()?.current?.panes.length == 1 &&
            terminal.viewWidth == baseWidth,
        'remove split',
      );
      await paneActions(first);
      await tap(find.text('Split down'));
      await wait(() => layout()?.current?.panes.length == 2, 'stacked panes');
      expect(terminal.viewWidth, baseWidth);
      expect(scroll.position.maxScrollExtent, 0);
      terminal.textInput('printf "STACKED-%s" READY');
      terminal.keyInput(TerminalKey.enter);
      await wait(
        () => terminal.buffer.getText().contains('STACKED-READY'),
        'typing into a stacked pane',
      );
      expect(terminal.viewWidth, baseWidth);
      expect(scroll.position.maxScrollExtent, 0);
      await mobileTabs(panes: true);
      await tabActions('Output');
      await close('tab');
      await wait(() => layout()?.current?.label != 'Output', 'closed test tab');
      await tap(find.byTooltip('Back to workspaces'));
      await workspaceActions('Mobile');
      await close('workspace');
      await wait(
        () => layout()?.active == original,
        'only the initial workspace remains',
      );
      await tap(find.byTooltip('Close tab list'));
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    semanticsEnabled: false,
  );
}
