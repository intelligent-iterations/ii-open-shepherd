import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/notifications/demo_alerts.dart';
import 'package:ii_open_shepherd/data/notifications/notification_links.dart';
import 'package:ii_open_shepherd/domain/demo_session.dart';
import 'package:ii_open_shepherd/main.dart';
import 'package:ii_open_shepherd/ui/demo/demo_page.dart';
import 'package:ii_open_shepherd/ui/herdr/herdr_navigation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xterm/xterm.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    DemoLinks.pending.value = null;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('relay/deviceStorage'),
          (call) async => call.method == 'list' ? [] : null,
        );
  });

  test('each pane has a stable notification address and independent state', () {
    final now = DateTime.utc(2026);
    final demo = DemoSession(now);
    final tabs = HerdrTabs.parse(demo.snapshot());
    expect(tabs.tabs, hasLength(4));
    expect(tabs.agents, hasLength(5));
    expect(tabs.current!.focused!.label, 'Cart');
    expect(tabs.agents.map((row) => row.agent.state).toSet(), {
      'working',
      'done',
      'blocked',
    });
    final next = demo.current.start('try\x1b[2J', DemoReply.tests, now);
    expect(next.payload, isNot(contains('try')));
    expect(demo.current.transcript, isNot(contains('\x1b[2J')));
    demo.advance(now);
    expect(demo.current.transcript, contains(next.reply.text));
    expect(demo.panes[DemoAgent.receipt]!.activity, 'Running');
    demo.advance(now.add(const Duration(minutes: 1)));
    expect(demo.panes[DemoAgent.receipt]!.activity, 'Completed');
    expect(DemoAgent.values.map(DemoAlerts.idFor).toSet(), hasLength(5));
    for (final agent in DemoAgent.values) {
      final original = DemoTarget(agent, agent.task);
      final target = DemoTarget.parse(original.payload)!;
      expect(target.agent, agent);
      expect(target.reply, agent.task);
    }
  });

  test('unknown targets never touch login routing', () {
    expect(DemoLinks.receive('demo.v1/123/bad'), isTrue);
    expect(DemoLinks.receive('demo.v2/Nova/tests'), isTrue);
    expect(DemoLinks.receive('real-link'), isFalse);
    expect(DemoLinks.pending.value, isNull);
    expect(NotificationLinks.pending.value, isNull);
  });

  String output(WidgetTester t) => t
      .widget<TerminalView>(find.byType(TerminalView))
      .terminal
      .buffer
      .getText();

  testWidgets('first launch, simulated reply, tab switching, exit and reset', (
    t,
  ) async {
    await t.pumpWidget(const RelayApp());
    await t.pumpAndSettle();
    await t.tap(find.text('Advanced'));
    await t.pumpAndSettle();
    await t.tap(find.text('Try demo session'));
    await t.pumpAndSettle();
    expect(find.text('Demo'), findsOneWidget);
    expect(find.text('Awaiting input'), findsOneWidget);
    expect(output(t), contains('empty cart'));
    final composer = find.descendant(
      of: find.byType(DemoPage),
      matching: find.byType(TextField),
    );
    await t.enterText(composer, 'review this please');
    await t.tap(find.byTooltip('Send message'));
    await t.pump();
    expect(find.text('Running'), findsOneWidget);
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
    expect(output(t), contains('regression test'));
    await t.tap(find.byTooltip('Next Herdr tab'));
    await t.pumpAndSettle();
    expect(find.text('Search'), findsOneWidget);
    await t.tap(find.byTooltip('Previous Herdr tab'));
    await t.pumpAndSettle();
    expect(output(t), contains('review this please'));
    await t.tap(find.byTooltip('Exit demo'));
    await t.pumpAndSettle();
    expect(find.byType(DemoPage), findsNothing);
    await t.ensureVisible(find.text('Advanced'));
    await t.pumpAndSettle();
    await t.tap(find.text('Advanced'));
    await t.pumpAndSettle();
    await t.tap(find.text('Try demo session'));
    await t.pumpAndSettle();
    expect(output(t), isNot(contains('review this please')));
    expect(find.text('Awaiting input'), findsOneWidget);
    final store = await SharedPreferences.getInstance();
    expect(store.getKeys(), isEmpty);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(DemoPage), findsNothing);
  });

  testWidgets(
    'agent picker focuses the correct pane and keeps a private draft',
    (t) async {
      await t.pumpWidget(const MaterialApp(home: DemoPage()));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'unfinished');
      await t.tap(find.byTooltip('View active agents'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('Receipts')));
      await t.pumpAndSettle();
      expect(output(t), contains('receipt retries'));
      expect(find.text('unfinished'), findsNothing);
      await t.tap(find.text('Cart'));
      await t.pumpAndSettle();
      expect(find.text('unfinished'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'cold and warm demo taps bypass saved logins and dismiss picker',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'host': 'example.test',
        'user': 'sample',
      });
      DemoLinks.receive(
        const DemoTarget(DemoAgent.guide, DemoReply.docs).payload,
      );
      await t.pumpWidget(const RelayApp());
      await t.pumpAndSettle();
      expect(find.text('Quick start'), findsOneWidget);
      expect(output(t), contains('23 examples'));
      await t.tap(find.byTooltip('Browse Herdr tabs'));
      await t.pumpAndSettle();
      DemoLinks.receive(
        const DemoTarget(DemoAgent.receipt, DemoReply.review).payload,
      );
      await t.pumpAndSettle();
      expect(find.text('Checkout'), findsOneWidget);
      expect(output(t), contains('regression test'));
      expect(DemoLinks.pending.value, isNull);
      await t.tap(find.byTooltip('Exit demo'));
      await t.pumpAndSettle();
      expect(find.text('example.test'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getKeys(), {
        'host',
        'user',
      });
    },
  );

  testWidgets(
    'unavailable alerts keep the offline reply usable on a narrow phone',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 540));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const MaterialApp(home: DemoPage()));
      await t.pumpAndSettle();
      await t.tap(find.text('Notify me'));
      await t.pump();
      expect(find.textContaining('Notifications off'), findsOneWidget);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(output(t), contains('All 18 tests passed'));
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
}
