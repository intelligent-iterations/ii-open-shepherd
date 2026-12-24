import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';

part 'herdr_agents.dart';
part 'herdr_controls.dart';
part 'herdr_models.dart';
part 'herdr_picker.dart';
part 'herdr_rows.dart';
part 'pane_reader.dart';

typedef HerdrAction =
    Future<Map<String, dynamic>> Function(
      String generation,
      Map<String, Object> request,
    );

class HerdrNavigation extends StatefulWidget {
  const HerdrNavigation({
    super.key,
    required this.load,
    this.compact = false,
    this.preferences,
    this.statuses,
    this.act,
    this.onSelectPane,
    this.beforeBrowse,
    this.onLayout,
    this.transport,
    this.session,
  });
  final Future<String> Function(String? target) load;
  final bool compact;
  final SharedPreferences? preferences;
  final HerdrAction? act;
  final ValueChanged<String>? onSelectPane;
  final VoidCallback? beforeBrowse;
  final ValueChanged<HerdrTabs>? onLayout;
  final Stream<String> Function()? statuses;
  final Object? transport;
  final String? session;
  @override
  State<HerdrNavigation> createState() => HerdrNavigationState();
}

class HerdrNavigationState extends State<HerdrNavigation>
    with WidgetsBindingObserver {
  final updates = ValueNotifier<HerdrTabs?>(null);
  HerdrTabs? get layout => updates.value;
  Timer? timer;
  Timer? retry;
  StreamSubscription<HerdrTabs>? feed;
  int epoch = 0;
  bool focusing = false;
  int generation = 0;
  bool changing = false, foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    listen();
  }

  @override
  void didUpdateWidget(HerdrNavigation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.transport, widget.transport) ||
        oldWidget.session != widget.session) {
      ++generation;
      updates.value = null;
      listen();
    }
  }

  void stop() {
    ++epoch;
    retry?.cancel();
    timer?.cancel();
    unawaited(feed?.cancel());
    feed = null;
  }

  void listen() {
    stop();
    if (!foreground) return;
    final subscribe = widget.statuses;
    if (subscribe == null) {
      unawaited(refresh());
      return;
    }
    final current = epoch;
    void disconnected() {
      if (!mounted || epoch != current) return;
      stop();
      unawaited(refresh());
      retry = Timer(const Duration(seconds: 8), listen);
    }

    feed = subscribe()
        .map(HerdrTabs.parse)
        .listen(
          (next) {
            if (!mounted || current != epoch || focusing) return;
            setState(() => updates.value = next);
            widget.onLayout?.call(next);
          },
          onDone: disconnected,
          onError: (Object _) => disconnected(),
          cancelOnError: true,
        );
  }

  Future<HerdrTabs?> refresh([String? target]) async {
    timer?.cancel();
    final request = ++generation;
    try {
      final state = HerdrTabs.parse(await widget.load(target));
      if (!mounted || request != generation) return null;
      setState(() => updates.value = state);
      widget.onLayout?.call(state);
      if (target != null && state.active != target) {
        throw StateError('Focus changed');
      }
      return state;
    } catch (_) {
      if (mounted && request == generation && target != null) {
        message('Could not switch tabs. Open the tab list and try again.');
      }
      return null;
    } finally {
      if (mounted && request == generation && foreground && feed == null) {
        timer = Timer(Duration(seconds: layout == null ? 30 : 8), refresh);
      }
    }
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.inactive) return;
    listen();
  }

  @override
  void dispose() {
    stop();
    updates.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> select(String id) async {
    if (changing) return;
    setState(() => changing = true);
    focusing = true;
    await refresh(id);
    focusing = false;
    if (mounted) setState(() => changing = false);
  }

  static const _flatKey = 'herdr.flatTabs';
  late bool flat = widget.preferences?.getBool(_flatKey) ?? false;

  void setFlat(bool value) {
    flat = value;
    unawaited(widget.preferences?.setBool(_flatKey, value));
  }

  Future<void> browse({bool agents = false}) async {
    if (changing) return;
    setState(() => changing = true);
    widget.beforeBrowse?.call();
    final initial = layout;
    final action = widget.act;
    var loading = refresh();
    final id = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      requestFocus: false,
      backgroundColor: context.colors.surface,
      builder: (sheet) => StatefulBuilder(
        builder: (context, redraw) {
          return FutureBuilder<HerdrTabs?>(
            future: loading,
            builder: (context, snapshot) {
              final waiting = snapshot.connectionState != ConnectionState.done;
              final tabs = snapshot.data ?? (waiting ? initial : null);
              if (tabs != null) {
                return ValueListenableBuilder<HerdrTabs?>(
                  valueListenable: updates,
                  builder: (_, value, _) => _TabPicker(
                    key: ValueKey((value ?? tabs).generation),
                    layout: value ?? tabs,
                    startOnAgents: agents,
                    flat: flat,
                    setFlat: setFlat,
                    action: action,
                    onSelectPane: widget.onSelectPane,
                    reload: () => refresh(),
                  ),
                );
              }
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        waiting
                            ? 'Loading Herdr tabs\u2026'
                            : 'Could not load Herdr tabs.',
                      ),
                      if (!waiting)
                        TextButton(
                          onPressed: () => redraw(() {
                            loading = refresh();
                          }),
                          child: const Text('Try again'),
                        ),
                      if (!waiting)
                        TextButton(
                          onPressed: () => Navigator.pop(sheet),
                          child: const Text('Close'),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
    if (!mounted) return;
    setState(() => changing = false);
    if (id != null) {
      await select(id);
    } else if (foreground && timer?.isActive != true) {
      await refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = layout?.current;
    final peers =
        layout?.tabs.where((t) => t.workspaceId == tab?.workspaceId).toList() ??
        [];
    void step(int delta) {
      final i = peers.indexWhere((t) => t.id == tab?.id);
      if (i >= 0 && peers.length > 1) {
        select(peers[(i + delta) % peers.length].id);
      }
    }

    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: 'Browse Herdr tabs',
            child: InkWell(
              onTap: changing ? null : browse,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 44),
                child: Row(
                  children: [
                    Icon(
                      tab?.rollup.icon ?? Icons.tab_rounded,
                      size: 18,
                      color: tab?.color(context) ?? context.colors.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tab?.label ?? 'Herdr tabs',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: context.colors.text,
                            ),
                          ),
                          if (tab != null)
                            Text(
                              [
                                if (tab.panes.length > 1 && tab.focused != null)
                                  tab.focused!.label,
                                tab.workspace,
                                tab.activity,
                                if (tab.agent.isNotEmpty) tab.agent,
                                if (tab.agents.length > 1)
                                  '+${tab.agents.length - 1}',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: tab.color(context),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.expand_more_rounded,
                      size: 18,
                      color: context.colors.subtle,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (layout case final info?)
          IconButton(
            tooltip: 'View agents',
            onPressed: changing ? null : () => browse(agents: true),
            icon: Badge.count(
              count: info.activeAgents,
              isLabelVisible: info.activeAgents > 0,
              backgroundColor:
                  info.agents.any((a) => a.agent.state == 'blocked')
                  ? context.colors.warning
                  : context.colors.live,
              textColor: context.colors.base,
              child: const Icon(Icons.smart_toy_outlined),
            ),
          ),
        if (!widget.compact && peers.length > 1)
          for (final (delta, icon, name) in [
            (-1, Icons.chevron_left_rounded, 'Previous Herdr tab'),
            (1, Icons.chevron_right_rounded, 'Next Herdr tab'),
          ])
            IconButton(
              tooltip: name,
              icon: Icon(icon),
              onPressed: changing ? null : () => step(delta),
            ),
      ],
    );
  }
}
