import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xterm/xterm.dart';

import '../../data/notifications/demo_alerts.dart';
import '../../data/notifications/local_alerts.dart';
import '../../domain/demo_session.dart';
import '../core/theme.dart';
import '../herdr/herdr_navigation.dart';

class DemoPage extends StatefulWidget {
  const DemoPage({super.key, this.initial});
  final DemoTarget? initial;

  @override
  State<DemoPage> createState() => _DemoPageState();
}

class _DemoPageState extends State<DemoPage> with WidgetsBindingObserver {
  final navigation = GlobalKey<HerdrNavigationState>();
  final session = DemoSession(DateTime.now());
  final alerts = DemoAlerts();
  final message = TextEditingController();
  final timers = <DemoAgent, Timer>{};
  bool asking = false;
  bool closed = false;
  String? notice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DemoLinks.pending.addListener(onAlert);
    if (widget.initial case final target?) session.open(target, cold: true);
    for (final pane in session.panes.values) {
      if (pane.due case final due?) {
        wake(pane.agent, due.difference(DateTime.now()));
      }
    }
  }

  void wake(DemoAgent agent, Duration delay) {
    timers[agent]?.cancel();
    timers[agent] = Timer(delay, () {
      if (closed) return;
      final p = session.panes[agent]!;
      if (p.pending case final target?) p.finish(target.reply);
      update();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!closed && state == AppLifecycleState.resumed) {
      session.advance(DateTime.now());
      update();
    }
  }

  void update() {
    setState(() {});
    navigation.currentState?.refresh();
  }

  void onAlert() {
    final target = DemoLinks.pending.value;
    if (target == null || closed) return;
    DemoLinks.pending.value = null;
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route);
    }
    session.open(target, cold: false);
    select(target.agent);
  }

  void select(DemoAgent agent, {bool refresh = true}) {
    FocusScope.of(context).unfocus();
    setState(() {
      session.select(agent);
      message.text = session.current.draft;
      notice = null;
    });
    if (refresh) navigation.currentState?.refresh();
  }

  Future<String> load(String? tab) async {
    if (tab != null && !closed) select(session.focused[tab]!, refresh: false);
    return session.snapshot();
  }

  void close() {
    if (closed) return;
    closed = true;
    DemoLinks.pending.removeListener(onAlert);
    WidgetsBinding.instance.removeObserver(this);
    for (final timer in timers.values) {
      timer.cancel();
    }
    alerts.close();
  }

  @override
  void dispose() {
    close();
    message.dispose();
    super.dispose();
  }

  Future<void> send({bool notify = false, String? suggestion}) async {
    final pane = session.current;
    final agent = pane.agent;
    final typed = suggestion ?? message.text.trim();
    if (asking ||
        closed ||
        pane.pending != null ||
        (typed.isEmpty && !notify)) {
      return;
    }
    final prompt = typed.isEmpty ? 'Send me an update' : typed;
    var allowed = false;
    if (notify) {
      setState(() => asking = true);
      try {
        allowed = await LocalAlerts.allowed(ask: true);
      } on Object {
        allowed = false;
      }
      if (closed) return;
      setState(() => asking = false);
      if (!mounted || pane != session.current) return;
    }

    if (suggestion == null) {
      pane.draft = '';
      message.clear();
    }
    FocusScope.of(context).unfocus();
    final delay = Duration(seconds: allowed ? 8 : 2);
    final due = DateTime.now().add(delay);
    final target = pane.start(
      prompt,
      DemoReply.choose(prompt, agent.task),
      due,
    );
    wake(agent, delay);
    notice = notify && !allowed
        ? 'Notifications off. Your reply will appear here.'
        : null;
    update();

    if (!allowed) return;
    final scheduled = await alerts.schedule(target, due);
    if (!closed && pane.pending == target && pane == session.current) {
      setState(
        () => notice = scheduled
            ? 'Go to your Home Screen now. Tap the reply to return.'
            : 'Could not schedule an alert. Your reply will appear here.',
      );
    }
  }

  String get suggestion => switch (session.agent) {
    DemoAgent.cart => 'Run tests',
    DemoAgent.receipt => 'Review changes',
    DemoAgent.lookup => 'Check search',
    DemoAgent.guide => 'Check docs',
    DemoAgent.bundle => 'Run build',
  };

  @override
  Widget build(BuildContext context) {
    final pane = session.current;
    final running = pane.pending != null;
    final canSend = !asking && !running;
    final status = HerdrAgent(session.agent.name, pane.state);
    return PopScope<void>(
      onPopInvokedWithResult: (popped, _) {
        if (popped) close();
      },
      child: Scaffold(
        backgroundColor: context.colors.base,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final short = box.maxHeight < 260;
              return Column(
                children: [
                  ColoredBox(
                    color: context.colors.surface,
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Exit demo',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close),
                        ),
                        const _DemoBadge(),
                        const SizedBox(width: 10),
                        Expanded(
                          child: HerdrNavigation(
                            key: navigation,
                            transport: session,
                            session: 'demo',
                            compact: box.maxWidth < 380,
                            beforeBrowse: () =>
                                FocusScope.of(context).unfocus(),
                            onSelectPane: (id) => select(
                              DemoAgent.values.firstWhere((a) => a.pane == id),
                            ),
                            load: load,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!short)
                    SizedBox(
                      height: 52,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          children: [
                            for (final agent in session.inTab(
                              session.agent.tab,
                            ))
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  showCheckmark: false,
                                  label: Text(agent.pane),
                                  selected: session.agent == agent,
                                  onSelected: (_) => select(agent),
                                ),
                              ),
                            Icon(
                              status.icon,
                              size: 17,
                              color: status.color(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              pane.activity,
                              style: TextStyle(color: status.color(context)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Expanded(
                    child: _DemoTerminal(
                      key: ValueKey(session.agent),
                      output: pane.transcript,
                    ),
                  ),
                  if (!short && running)
                    const LinearProgressIndicator(minHeight: 2),
                  if (!short && notice != null && running)
                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Text(
                        notice!,
                        style: TextStyle(color: context.colors.live),
                      ),
                    ),
                  if (!short && !running)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          TextButton.icon(
                            onPressed: canSend
                                ? () => send(suggestion: suggestion)
                                : null,
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: Text(suggestion),
                          ),
                          TextButton.icon(
                            onPressed: canSend
                                ? () => send(notify: true)
                                : null,
                            icon: const Icon(Icons.notifications_outlined),
                            label: const Text('Notify me'),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
                    child: TextField(
                      controller: message,
                      enabled: canSend,
                      autocorrect: false,
                      enableSuggestions: false,
                      enableIMEPersonalizedLearning: false,
                      inputFormatters: [LengthLimitingTextInputFormatter(500)],
                      textInputAction: TextInputAction.send,
                      onChanged: (value) => pane.draft = value,
                      onSubmitted: (_) => send(),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: running
                            ? '${status.name} is working...'
                            : 'Message ${status.name}',
                        suffixIcon: IconButton(
                          tooltip: 'Send message',
                          onPressed: canSend ? () => send() : null,
                          icon: const Icon(Icons.arrow_upward_rounded),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DemoBadge extends StatelessWidget {
  const _DemoBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(6),
      color: context.colors.highlightMed,
    ),
    child: Padding(
      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      child: Text(
        'Demo',
        style: TextStyle(
          color: context.colors.accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

class _DemoTerminal extends StatefulWidget {
  const _DemoTerminal({super.key, required this.output});
  final String output;

  @override
  State<_DemoTerminal> createState() => _DemoTerminalState();
}

class _DemoTerminalState extends State<_DemoTerminal> {
  late final terminal = Terminal(maxLines: 500)..write(widget.output);

  @override
  void didUpdateWidget(_DemoTerminal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.output == oldWidget.output) return;
    if (widget.output.startsWith(oldWidget.output)) {
      terminal.write(widget.output.substring(oldWidget.output.length));
    } else {
      terminal.write('\x1b[2J\x1b[H${widget.output}');
    }
  }

  @override
  Widget build(BuildContext context) => TerminalView(
    terminal,
    readOnly: true,
    autofocus: false,
    theme: context.colors.terminal,
    padding: const EdgeInsets.all(12),
    textStyle: const TerminalStyle(fontSize: 14, fontFamily: monoFamily),
  );
}
