part of 'shell_test.dart';

Future<void> checkAgentSwitcher(WidgetTester t, Terminal term) async {
  final nav = find.byType(HerdrNavigation);
  HerdrTab current() => t.state<HerdrNavigationState>(nav).layout!.current!;
  final pane = current().focused!.id;
  term.textInput(
    r''' herdr pane report-agent "$HERDR_PANE_ID" --agent example --source test --state working --seq 1 >/dev/null && printf "OUTPUT-%s" READY && sleep 45''',
  );
  term.keyInput(TerminalKey.enter);
  await until(
    t,
    () =>
        current().state == 'working' &&
        term.buffer.getText().contains('OUTPUT-READY'),
    'agent reported work',
  );
  Future<void> tap(Finder finder) async {
    await until(t, () => finder.evaluate().isNotEmpty, 'waiting for $finder');
    await t.pumpAndSettle();
    await t.ensureVisible(finder);
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  Finder toggle(String label) => find.byTooltip(label).evaluate().isNotEmpty
      ? find.byTooltip(label)
      : find.text(label);
  await tap(find.byTooltip('Browse Herdr tabs'));
  await tap(toggle('All tabs'));
  expect(find.widgetWithText(ListTile, 'Working'), findsOneWidget);
  await tap(find.widgetWithText(ListTile, 'Editor'));
  await until(
    t,
    () => current().label == 'Editor',
    'flat selection changed workspace',
  );
  await tap(find.byTooltip('Browse Herdr tabs'));
  expect(find.widgetWithText(ListTile, 'Logs'), findsOneWidget);
  await tap(toggle('Workspaces'));
  await tap(find.byTooltip('Close tab list'));
  await tap(find.byTooltip('View active agents'));
  final agent = find.byKey(ValueKey(pane));
  await tap(
    find.descendant(of: agent, matching: find.byIcon(Icons.subject_rounded)),
  );
  await until(
    t,
    () => find.textContaining('OUTPUT-READY').evaluate().isNotEmpty,
    'reviewed cross-workspace output',
  );
  await tap(find.byTooltip('Close reader'));
  expect(current().label, 'Editor');
  await tap(agent);
  await until(
    t,
    () => current().focused?.id == pane,
    'agent focused the exact pane',
  );
}
