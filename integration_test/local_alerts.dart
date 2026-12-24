part of 'shell_test.dart';

// Run against a disposable SSH account and a simulator with alerts allowed.
// Herdr receives generic working/idle reports. No provider account is used.
void localAlertTests() {
  testWidgets('Reply text arrives intact in iOS Notification Center', (
    t,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final source = _SampleReplies();
    final ios = FlutterLocalNotificationsPlugin();
    await LocalAlerts.initialize();
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AlertButton(
            source: source,
            defaultMode: AlertMode.preview,
            prefs: prefs,
          ),
        ),
      ),
    );
    await until(
      t,
      () => find.byTooltip('Local alerts on').evaluate().isNotEmpty,
      'reply watcher established a baseline',
    );
    expect(source.mode, AlertMode.preview);
    final reply = 'All checks passed. ✅\nBuild ${source.identity} is ready.';
    final cursor = 'localAlerts.${source.identity}.cursor';
    final links = prefs.getStringList('notificationLinks.v1');
    const missing = CompletionFrame(
      'example',
      {'w1:p1': 1, 'w1:p2': 1},
      {},
      {'w1:p2': '   '},
    );
    source.events.add(missing);
    await until(
      t,
      () => prefs.getString(cursor) == missing.cursor,
      'missing replies advance the checkpoint without alerting',
    );
    expect(prefs.getStringList('notificationLinks.v1'), links);
    expect(
      (await ios.getActiveNotifications()).where(
        (n) => n.title == source.label,
      ),
      isEmpty,
    );
    source.events.add(
      CompletionFrame(
        'example',
        const {'w1:p1': 2, 'w1:p2': 1},
        const {},
        {'w1:p1': reply},
      ),
    );
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: 200));
      if ((await ios.getActiveNotifications()).any((n) => n.body == reply)) {
        break;
      }
    }
    final match = (await ios.getActiveNotifications()).singleWhere(
      (n) => n.body == reply,
    );
    expect(match.title, source.label);
    expect(match.payload, matches(r'^[A-Za-z0-9_-]{24}$'));
    expect(
      prefs.getString('localAlerts.${source.identity}.cursor'),
      isNot(contains(reply)),
    );
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    await source.events.close();
  });

  testWidgets('Offline demo schedules and delivers the actual agent reply', (
    t,
  ) async {
    await LocalAlerts.initialize();
    final plugin = FlutterLocalNotificationsPlugin();
    final alerts = DemoAlerts();
    addTearDown(alerts.close);
    const reply = DemoTarget(DemoAgent.cart, DemoReply.tests);
    final id = DemoAlerts.idFor(reply.agent);
    final due = DateTime.now().add(const Duration(seconds: 4));
    expect(await alerts.schedule(reply, due), isTrue);
    final pending = await plugin.pendingNotificationRequests();
    expect(pending.singleWhere((n) => n.id == id).payload, reply.payload);
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final active = await plugin.getActiveNotifications();
      if (active.any((n) => n.id == id)) break;
    }
    final match = (await plugin.getActiveNotifications()).singleWhere(
      (n) => n.id == id,
    );
    expect(match.body, reply.reply.text);
    expect(match.payload, reply.payload);
  });

  testWidgets('Herdr sends a completion through SSH to iOS Notification Center', (
    t,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await t.pumpWidget(const SizedBox.shrink());
    await prefs.remove(endpoint.resumeKey);
    await prefs.remove(endpoint.autoHerdrKey);
    await prefs.setString(endpoint.pinKey, pin);
    await prefs.remove(endpoint.pluginKey);
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await enterPassword(t);
    FocusManager.instance.primaryFocus?.unfocus();
    await t.pumpAndSettle();
    await openAdvanced(t);
    expect(
      t.widget<SwitchListTile>(find.byType(SwitchListTile).first).value,
      isTrue,
    );
    final connect = find.text('Open SSH shell');
    await t.ensureVisible(connect);
    await t.tap(connect);
    final name = 'notify-${DateTime.now().millisecondsSinceEpoch}';
    await until(
      t,
      () => find.byType(TerminalView).evaluate().isNotEmpty,
      'SSH connected',
    );
    await launchHerdrFromShell(t, command: 'herdr --session $name');
    final enabled = find.byTooltip('Local alerts on');
    await until(
      t,
      () => enabled.evaluate().isNotEmpty,
      'SSH watcher ready and iOS permission granted',
    );
    expect(prefs.getBool(endpoint.pluginKey), isTrue);
    // Generic test agents have no transcript. Request the private counter mode.
    await t.tap(enabled);
    await t.pumpAndSettle();
    await t.tap(find.text('Completion only'));
    await t.pumpAndSettle();
    await until(t, () => enabled.evaluate().isNotEmpty, 'counter baseline');
    final ios = FlutterLocalNotificationsPlugin();
    Terminal terminal() =>
        t.widget<TerminalView>(find.byType(TerminalView)).terminal;
    Future<int> delivered() async {
      final items = await ios.getActiveNotifications();
      return items
          .where(
            (n) =>
                n.title == 'Herdr · $name' &&
                (n.body?.startsWith('Pane w1:p1 · Turn ') ?? false),
          )
          .length;
    }

    const cmd =
        r'herdr pane report-agent "$HERDR_PANE_ID" --agent example --source test --state';
    Future<void> turn(int sequence) async {
      final term = terminal();
      term.textInput(
        ' $cmd working --seq $sequence >/dev/null && sleep 3 && $cmd idle --seq ${sequence + 1} >/dev/null && printf "TURN-%s" $sequence',
      );
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => term.buffer.getText().contains('TURN-$sequence'),
        'Herdr accepted the activity reports',
      );
    }

    expect(await delivered(), 0);
    // Keep the reporting process alive after idle. Herdr removes an agent when
    // its process exits, just as it does when a user quits an interactive CLI.
    const hold = bool.fromEnvironment('SSH_TAP_QA') ? 55 : 12;
    terminal().textInput(
      r""" herdr tab rename "$(herdr api snapshot | python3 -c 'import sys,json; print(json.load(sys.stdin)["result"]["snapshot"]["focused_tab_id"])')" Origin >/dev/null && herdr tab create --label Elsewhere --cwd /tmp --no-focus >/dev/null && """
      '$cmd working --seq 1 >/dev/null && sleep 8 && $cmd idle --seq 2 >/dev/null && printf "ARRIVED-%s" TARGET && sleep $hold',
    );
    terminal().keyInput(TerminalKey.enter);
    await until(
      t,
      () =>
          find.text('Origin').evaluate().isNotEmpty &&
          find.textContaining('Working').evaluate().isNotEmpty,
      'real Herdr status reached the live header',
    );
    await t.tap(find.byTooltip('Next Herdr tab'));
    await until(
      t,
      () => find.text('Elsewhere').evaluate().isNotEmpty,
      'selected a different tab before completion',
    );
    // The newest finished agent carries the unread dot until it is viewed.
    Finder section(String title) => find.descendant(
      of: find.byKey(ValueKey('agents:$title')),
      matching: find.text('1'),
    );
    await t.tap(find.byTooltip('View agents'));
    await until(
      t,
      () => section('Working').evaluate().isNotEmpty,
      'picker lists the working agent on the other tab',
    );
    if (!const bool.fromEnvironment('SSH_TAP_QA')) {
      await until(
        t,
        () =>
            section('Recently finished').evaluate().isNotEmpty &&
            find
                .byWidgetPredicate(
                  (w) => w is Icon && w.semanticLabel == 'Finished, new',
                )
                .evaluate()
                .isNotEmpty,
        'open picker moved the agent to recently finished, marked unseen',
      );
      for (var i = 0; i < 24 && await delivered() == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await t.pump();
      }
      expect(await delivered(), 1);
      final notification = (await ios.getActiveNotifications()).singleWhere(
        (n) =>
            n.title == 'Herdr · $name' &&
            (n.body?.startsWith('Pane w1:p1 · Turn ') ?? false),
      );
      expect(notification.payload, matches(r'^[A-Za-z0-9_-]{24}$'));
      NotificationLinks.open(prefs, notification.payload);
    }
    // In SSH_TAP_QA, XCUITest taps the real system banner instead.
    await until(
      t,
      () =>
          find.text('Origin').evaluate().isNotEmpty &&
          find.byTooltip('Close tab list').evaluate().isEmpty &&
          terminal().buffer.getText().contains('ARRIVED-TARGET'),
      'notification focused the exact completing pane',
      timeout: const Duration(seconds: 55),
    );
    await until(
      t,
      () => find.textContaining('Idle').evaluate().isNotEmpty,
      'Herdr marked the completed tab seen',
    );
    if (const bool.fromEnvironment('SSH_TAP_QA')) {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Text('Notification opened the original pane')),
        ),
      );
      await t.pumpAndSettle();
      await Future<void>.delayed(const Duration(seconds: 8));
      return;
    }
    // Finish a turn with the SSH transport closed. The original session remains
    // running on the disposable host and must report it once after reattachment.
    terminal().textInput(
      ' $cmd working --seq 3 >/dev/null && printf "AWAY-%s" READY && sleep 4 && $cmd idle --seq 4 >/dev/null && sleep 10',
    );
    terminal().keyInput(TerminalKey.enter);
    await until(
      t,
      () => terminal().buffer.getText().contains('AWAY-READY'),
      'task started before disconnect',
    );
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    await Future<void>.delayed(const Duration(seconds: 6));
    expect(await delivered(), 1, reason: 'no network push while SSH is closed');
    await prefs.reload();
    expect(prefs.getStringList(endpoint.resumeKey)?.last, name);
    await t.pumpWidget(
      MaterialApp(
        home: ShellPage(
          endpoint: endpoint,
          secret: password,
          keyText: null,
          prefs: prefs,
          herdr: true,
        ),
      ),
    );
    await until(
      t,
      () => enabled.evaluate().isNotEmpty,
      'saved local subscription resumed',
    );
    for (var i = 0; i < 30 && await delivered() < 2; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await t.pump();
    }
    expect(await delivered(), 2, reason: 'one missed completion was recovered');
    await Future<void>.delayed(const Duration(seconds: 11));
    await t.pump();
    expect(await delivered(), 2, reason: 'unchanged counters stayed silent');
    await t.tap(enabled);
    await until(
      t,
      () => find.text('Off').evaluate().isNotEmpty,
      'alert settings',
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Off'));
    await t.pumpAndSettle();
    await turn(5);
    await Future<void>.delayed(const Duration(seconds: 3));
    expect(
      await delivered(),
      2,
      reason: 'turns after disabling alerts stay silent',
    );
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
  });
}

// Controlled frames exercise the same widget and system notification channel
// without supplying any real user's conversation to a simulator.
class _SampleReplies implements TerminalAlertSource {
  final events = StreamController<CompletionFrame>();
  AlertMode? mode;
  @override
  final identity = DateTime.now().microsecondsSinceEpoch.toString();
  @override
  String get label => 'Example';
  @override
  Object get transport => this;
  @override
  String get previewDescription => 'Sample reply';

  @override
  Stream<CompletionFrame> watch(AlertMode selected, CompletionFrame? previous) {
    mode = selected;
    events.add(const CompletionFrame('example', {'w1:p1': 0}, {}, {}));
    return events.stream;
  }
}
