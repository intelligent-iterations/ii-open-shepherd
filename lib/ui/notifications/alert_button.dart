import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/notifications/completion_watch.dart';
import '../../data/notifications/local_alerts.dart';
import '../../data/notifications/notification_links.dart';
import '../../domain/terminal_alert_source.dart';

class AlertButton extends StatefulWidget {
  const AlertButton({
    super.key,
    required this.source,
    required this.prefs,
    this.defaultMode = AlertMode.off,
  });
  final AlertMode defaultMode;
  final TerminalAlertSource source;
  final SharedPreferences prefs;

  @override
  State<AlertButton> createState() => _AlertButtonState();
}

enum _WatchAction { start, stop }

class _AlertButtonState extends State<AlertButton> with WidgetsBindingObserver {
  final _watchChanges = ValueNotifier<int>(0);
  late final watch = CompletionWatch(() {
    if (mounted) {
      _watchChanges.value++;
      setState(() {});
    }
  });

  String get setting => 'localAlerts.${widget.source.identity}';
  String get checkpoint => '$setting.cursor';
  AlertMode mode = AlertMode.off;
  StreamSubscription<void>? subscription;
  Timer? retry;
  int epoch = 0;
  int retries = 0;
  bool listening = false;
  String? problem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    restore();
  }

  @override
  void didUpdateWidget(AlertButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source.identity != widget.source.identity ||
        !identical(oldWidget.source.transport, widget.source.transport)) {
      stop();
      restore();
    }
  }

  void restore() {
    problem = null;
    retries = 0;
    mode = widget.defaultMode.forSession(
      widget.prefs.getString(setting),
      supportsReplies: widget.source.previewDescription != null,
    );
    if (mode != AlertMode.off) {
      // A saved choice is scoped to the pinned account and Herdr session.
      unawaited(start(ask: !widget.prefs.containsKey(setting)));
    }
  }

  void stop() {
    watch.stop(notify: false);
    requesting = false;
    epoch++;
    retry?.cancel();
    unawaited(subscription?.cancel());
    subscription = null;
    listening = false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mode != AlertMode.off &&
        !requesting &&
        !watch.active) {
      unawaited(start(ask: false));
    }
  }

  bool requesting = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watchChanges.dispose();
    stop();
    super.dispose();
  }

  Future<void> start({required bool ask}) async {
    stop();
    final run = epoch;
    bool active() => mounted && epoch == run;
    void disconnected() {
      if (!active()) return;
      stop();
      setState(() => problem = 'Reconnecting alerts');
      retry = Timer(
        Duration(seconds: min(30, 2 << min(4, retries++))),
        () => start(ask: false),
      );
    }

    try {
      requesting = ask;
      final bool granted;
      try {
        granted = await LocalAlerts.allowed(ask: ask);
      } finally {
        if (active()) requesting = false;
      }
      if (!active()) return;
      if (!granted) {
        setState(
          () => problem = ask
              ? 'Allow notifications in device settings'
              : 'Choose an alert type to enable notifications',
        );
        if (ask && mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(problem!)));
        }
        return;
      }
      final old = widget.prefs.getString(checkpoint);
      CompletionFrame? last;
      if (old != null) {
        try {
          last = CompletionFrame.decode(old);
        } on Object {
          // Re-baseline a damaged checkpoint without replaying history.
        }
      }
      final stream = widget.source.watch(mode, last);
      subscription = stream
          .asyncMap<void>((frame) async {
            if (!active()) return;
            if (!listening) {
              setState(() {
                listening = true;
                problem = null;
                retries = 0;
              });
            }
            if (last?.cursor == frame.cursor) {
              watch.checked(delivered: false);
              return;
            }
            var delivered = false;
            if (last != null && frame.generation != last?.generation) {
              watch.stop();
            }
            for (final pane in frame.advancedSince(last)) {
              if (!active()) return;
              final body = mode.notificationBody(frame, pane);
              if (body == null) continue;
              final payload = await NotificationLinks.save(
                widget.prefs,
                widget.source.identity,
                frame.generation,
                pane,
              );
              if (!active()) return;
              await LocalAlerts.show(widget.source.label, body, payload);
              delivered = true;
            }
            if (!active()) return;
            last = frame;
            await widget.prefs.setString(checkpoint, frame.cursor);
            if (active()) watch.checked(delivered: delivered);
          })
          .listen(
            (_) {},
            onDone: disconnected,
            onError: (Object _) => disconnected(),
            cancelOnError: true,
          );
    } on Object {
      disconnected();
    }
  }

  Future<void> choose() async {
    final source = widget.source;
    final supported =
        listening && mode != AlertMode.off && await CompletionWatch.available();
    if (!mounted ||
        source.identity != widget.source.identity ||
        !identical(source.transport, widget.source.transport)) {
      return;
    }
    final choice = await showModalBottomSheet<Object>(
      isScrollControlled: true,
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: Text('${source.label} alerts'),
                subtitle: Text(
                  problem ??
                      'Checks over SSH while connected. If your phone suspends the app, it checks for missed turns when you return.',
                ),
              ),
              if (supported)
                ListenableBuilder(
                  listenable: _watchChanges,
                  builder: (context, _) => ListTile(
                    leading: Icon(
                      watch.active
                          ? Icons.stop_circle_outlined
                          : Icons.timer_outlined,
                    ),
                    title: Text(
                      watch.active
                          ? 'Stop background watch'
                          : 'Watch for 15 minutes',
                    ),
                    subtitle: Text(
                      watch.active
                          ? 'Stops after the next completion. Foreground alerts stay on.'
                          : 'Keep checking after you switch apps, until the next completion. iOS can end the watch early.',
                    ),
                    onTap: () => Navigator.pop(
                      context,
                      watch.active ? _WatchAction.stop : _WatchAction.start,
                    ),
                  ),
                ),
              for (final option in AlertMode.values)
                if (option != AlertMode.preview ||
                    source.previewDescription != null)
                  ListTile(
                    title: Text(switch (option) {
                      AlertMode.off => 'Off',
                      AlertMode.basic => 'Completion only',
                      AlertMode.preview => 'Include reply previews',
                    }),
                    subtitle: switch (option) {
                      AlertMode.preview => Text(source.previewDescription!),
                      AlertMode.basic => Text(
                        source.previewDescription == null
                            ? 'Session, pane and turn number only. Reply text needs Python on your SSH host.'
                            : 'Show the session, pane and turn number. Keep reply text private.',
                      ),
                      AlertMode.off => null,
                    },
                    trailing: (listening ? mode : AlertMode.off) == option
                        ? const Icon(Icons.check_rounded)
                        : null,
                    onTap: () => Navigator.pop(context, option),
                  ),
            ],
          ),
        ),
      ),
    );
    if (choice == null ||
        !mounted ||
        source.identity != widget.source.identity ||
        !identical(source.transport, widget.source.transport)) {
      return;
    }
    if (choice == _WatchAction.stop) {
      watch.stop();
      return;
    }
    if (choice == _WatchAction.start) {
      if (!listening || mode == AlertMode.off || watch.active) return;
      final run = epoch;
      final granted = await watch.begin();
      if (!mounted || run != epoch) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            granted
                ? 'Watching for the next completion for up to 15 minutes.'
                : 'iOS could not start the watch. Alerts will check again when you return.',
          ),
        ),
      );
      return;
    }
    if (choice is! AlertMode) return;
    final changed = choice != mode;
    stop();
    final run = epoch;
    setState(() {
      mode = choice;
      problem = null;
    });
    if (changed || mode == AlertMode.off) await widget.prefs.remove(checkpoint);
    if (!mounted || run != epoch) return;
    await widget.prefs.setString(setting, choice.name);
    if (mounted && run == epoch && choice != AlertMode.off) {
      await start(ask: true);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: choose,
    tooltip: watch.active
        ? 'Background watch active'
        : problem ?? (listening ? 'Local alerts on' : 'Local alerts'),
    icon: Icon(
      watch.active
          ? Icons.timer_rounded
          : problem != null
          ? Icons.notifications_paused_outlined
          : listening
          ? Icons.notifications_active_outlined
          : Icons.notifications_none_rounded,
    ),
  );
}
