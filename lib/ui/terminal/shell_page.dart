import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xterm/xterm.dart';

import '../../data/notifications/herdr_alerts.dart';
import '../../data/notifications/notification_links.dart';
import '../../data/ssh/connection_failure.dart';
import '../../data/ssh/image_upload.dart';
import '../../data/ssh/session_heartbeat.dart';
import '../../data/ssh/shell_connection.dart';
import '../../data/ssh/terminal_text.dart';
import '../../domain/endpoint.dart';
import '../../domain/tailnet_host.dart';
import '../../domain/terminal_alert_source.dart';
import '../core/paste_button.dart';
import '../core/photo_library.dart';
import '../core/theme.dart';
import '../herdr/herdr_navigation.dart';
import '../notifications/alert_button.dart';
import 'herdr_scroll.dart';
import 'session_picker.dart';
import 'special_keys.dart';
import 'special_keys_controller.dart';
import 'terminal_input_hit.dart';
import 'terminal_keyboard.dart';
import 'terminal_mouse.dart';
import 'terminal_viewport.dart';

part 'host_verification.dart';
part 'session_status.dart';
part 'shell_detection.dart';
part 'shell_input.dart';
part 'shell_links.dart';
part 'shell_storage.dart';
part 'shell_view.dart';

class ShellPage extends StatefulWidget {
  const ShellPage({
    super.key,
    required this.endpoint,
    required this.secret,
    required this.keyText,
    required this.prefs,
    this.createConnection = ShellConnection.new,
    this.requiredPin,
    this.onAuthenticated,
    this.herdr = false,
    this.pickSession = false,
    this.plainLogin = false,
    this.terminalOnly = false,
    this.autoHerdr = false,
    this.discoverPeers = false,
  });
  final ShellConnection Function() createConnection;
  final Future<void> Function(String pin)? onAuthenticated;
  final String? requiredPin;
  final bool herdr;
  final bool pickSession;
  final bool plainLogin;
  final bool terminalOnly;
  final bool autoHerdr;
  final bool discoverPeers;
  final Endpoint endpoint;
  final String secret;
  final String? keyText;
  final SharedPreferences prefs;
  @override
  State<ShellPage> createState() => _ShellPageState();
}

enum _Phase { connecting, live, ended, failed }

class _ShellPageState extends State<ShellPage> with WidgetsBindingObserver {
  final viewportKey = GlobalKey<TerminalViewportState>();
  final viewport = ValueNotifier<HerdrTab?>(null);
  final terminal = Terminal(
    maxLines: 5000,
    mouseHandler: const TerminalMouse(),
  );
  final view = GlobalKey<TerminalViewState>();
  final navigationKey = GlobalKey<HerdrNavigationState>();
  static const keyboard = MethodChannel('relay/terminalKeyboard');
  bool get nativeKeyboard => defaultTargetPlatform == TargetPlatform.iOS;
  final focus = FocusNode();
  final String terminalId = _randomId();
  late bool herdrEnabled = widget.herdr;
  bool browseRequested = false;
  String? herdrSession;
  String? savedSession;
  String? selectedSession;
  bool tuiVisible = false;
  bool choosingSession = false;
  HerdrTarget? offeredTarget;
  bool openingTarget = false;
  Timer? linkDeadline;
  bool closing = false;
  DateTime? backgroundSince;
  StreamSubscription<dynamic>? networkChanges;

  void rememberSession(String? name) {
    if (name == savedSession) return;
    final pin = widget.prefs.getString(widget.endpoint.pinKey);
    if (pin == null) return;
    savedSession = name;
    final key = widget.endpoint.resumeKey;
    if (name == null) {
      unawaited(widget.prefs.remove(key));
    } else {
      unawaited(widget.prefs.setStringList(key, [pin, name]));
    }
  }

  int screenGeneration = 0;
  int? detecting;
  void updateHerdr(String name) => setState(() => herdrSession = name);
  Timer? detectionRetry;
  ShellConnection? connection;

  static String _randomId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Timer? retryTimer;
  SessionHeartbeat? heartbeat;
  int retries = 0;
  bool recover = false;
  bool foreground = true;
  double scrollRemainder = 0;
  bool keyboardOpenAtTouchDown = false;
  bool hasHeader = false;
  final keys = SpecialKeysController();
  void keysChanged() => setState(() {});

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (!foreground) {
      backgroundSince ??= DateTime.now();
      heartbeat?.pause();
      retryTimer?.cancel();
      return;
    }
    final since = backgroundSince;
    backgroundSince = null;
    heartbeat?.resume(
      afterLongPause:
          since != null &&
          DateTime.now().difference(since) >= const Duration(minutes: 1),
    );
    if (recover && connection == null) unawaited(start());
    if (live &&
        connection != null &&
        herdrSession == null &&
        terminal.isUsingAltBuffer) {
      unawaited(detectHerdr(connection!, screenGeneration));
    }
    unawaited(openPendingLink());
  }

  bool live = false, ctrl = false, wasConnected = false, failed = false;
  bool sendingImages = false;
  String status = 'Connecting\u2026';
  String? trustError;
  String? verifiedPin;

  _Phase get phase => live
      ? _Phase.live
      : (status == 'Connecting\u2026' || recover)
      ? _Phase.connecting
      : failed
      ? _Phase.failed
      : _Phase.ended;

  @override
  void initState() {
    super.initState();
    final saved = widget.prefs.getStringList(widget.endpoint.resumeKey);
    if (!widget.plainLogin &&
        (widget.herdr || widget.pickSession) &&
        saved != null &&
        saved.length == 2 &&
        saved.first == widget.prefs.getString(widget.endpoint.pinKey) &&
        RegExp(r'^[a-zA-Z0-9_-][a-zA-Z0-9_.-]{0,63}$').hasMatch(saved.last)) {
      savedSession = saved.last;
    }
    NotificationLinks.pending.addListener(linkChanged);
    keys.addListener(keysChanged);
    final target = NotificationLinks.pending.value;
    if (widget.herdr &&
        target != null &&
        target.matches(widget.endpoint, widget.prefs)) {
      savedSession = target.session;
    }
    if (nativeKeyboard) {
      keyboard.setMethodCallHandler(handleKeyboard);
    }
    if (nativeKeyboard || defaultTargetPlatform == TargetPlatform.android) {
      networkChanges = const EventChannel('relay/networkChanges')
          .receiveBroadcastStream()
          .listen(
            (_) {
              if (!mounted || !foreground || closing) return;
              heartbeat?.recheck();
              if (recover && connection == null) unawaited(start());
            },
            onError: (Object _) {
              /* The SSH heartbeat also works without path hints. */
            },
          );
    }
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => start());
  }

  Future<void> start() async {
    if (!mounted || closing || connection != null) return;
    retryTimer?.cancel();
    final active = connection = widget.createConnection();
    setState(() {
      failed = false;
      trustError = null;
      verifiedPin = null;
      status = wasConnected ? 'Reconnecting\u2026' : 'Connecting\u2026';
    });
    try {
      await runShell(active);
    } catch (e) {
      if (mounted) {
        setState(() {
          recover =
              (wasConnected || savedSession != null) &&
              trustError == null &&
              isTransportFailure(e);
          failed = true;
          status = trustError ?? explainFailure(e);
        });
      }
    } finally {
      linkDeadline?.cancel();
      linkDeadline = null;
      terminal.onOutput = null;
      terminal.onResize = null;
      detectionRetry?.cancel();
      screenGeneration++;
      browseRequested = hasHeader = false;
      heartbeat?.pause();
      heartbeat = null;
      active.close();
      connection = null;
      if (mounted) {
        if (nativeKeyboard) {
          unawaited(keyboard.invokeMethod<bool>('hide', terminalId));
        }
        setState(() {
          live = false;
          ctrl = false;
          if (recover) status = 'Reconnecting\u2026';
        });
        herdrSession = null;
        if (recover && foreground) {
          final seconds = min(30, 1 << min(retries++, 5));
          retryTimer = Timer(Duration(seconds: seconds), start);
        }
      }
    }
  }

  Future<void> runShell(ShellConnection active) async {
    final destination = NotificationLinks.pending.value;
    final pick = widget.pickSession && !wasConnected && destination == null;
    final resume = herdrSession ?? selectedSession ?? savedSession;
    final session = await active.open(
      endpoint: widget.endpoint,
      secret: widget.secret,
      keyText: widget.keyText,
      verify: verify,
      terminalId: herdrEnabled && !widget.terminalOnly ? terminalId : null,
      selectSession: pick ? selectSession : null,
      directSession: selectedSession,
      resumeSession: resume,
      startHerdr:
          !widget.plainLogin &&
          widget.herdr &&
          widget.autoHerdr &&
          destination == null,
      resumeGeneration:
          destination != null &&
              destination.session == resume &&
              destination.matches(widget.endpoint, widget.prefs)
          ? destination.generation
          : null,
      columns: terminal.viewWidth,
      rows: terminal.viewHeight,
    );
    if (!mounted) return;
    if (!active.supportsHerdr) {
      herdrSession = null;
      rememberSession(null);
    }
    terminal.onResize = session.resizeTerminal;
    terminal.onOutput = (data) => session.write(encodeInput(data));
    session.resizeTerminal(terminal.viewWidth, terminal.viewHeight);
    final firstLogin = !wasConnected;
    setState(() {
      recover = false;
      retries = 0;
      live = true;
      wasConnected = true;
      status = 'Connected';
    });
    final monitor = heartbeat = SessionHeartbeat(
      ping: active.checkAlive,
      onLost: active.close,
    );
    if (foreground) monitor.resume();
    if (selectedSession != null) rememberSession(selectedSession);
    final display = terminalDisplay(active, monitor);
    final output = Future.wait([
      terminalText(session.stdout).forEach(display),
      terminalText(session.stderr).forEach(display),
      session.done,
    ], eagerError: true);
    onShellReady(active, firstLogin: firstLogin);
    await output;
    if (mounted) {
      recover =
          session.exitSignal?.signalName == 'HUP' ||
          (session.exitCode == null && session.exitSignal == null);
      if (!recover) {
        herdrSession = null;
        rememberSession(null);
      }
      setState(
        () => status = session.exitCode == null
            ? 'Disconnected'
            : 'Shell exited · ${session.exitCode}',
      );
    }
  }

  Future<String?> selectSession(List<String> names) async {
    if (!mounted || closing) return null;
    if (names.isNotEmpty) setState(() => choosingSession = true);
    final choice = names.isEmpty
        ? 'default'
        : await chooseSession(
            context,
            widget.endpoint.host,
            names,
            savedSession,
          );
    if (!mounted || closing) return null;
    if (choosingSession) setState(() => choosingSession = false);
    if (choice == null) {
      back();
      return null;
    }
    selectedSession = choice;
    return choice;
  }

  Uint8List encodeInput(String data) {
    if (ctrl && data.length == 1) {
      final code = data.toUpperCase().codeUnitAt(0);
      if (code >= 64 && code <= 95) data = String.fromCharCode(code & 31);
      resetKeyboard();
      setState(() => ctrl = false);
    }
    return utf8.encode(data);
  }

  void Function(String) terminalDisplay(
    ShellConnection active,
    SessionHeartbeat monitor,
  ) {
    var alternate = false;
    void display(String text) {
      if (!mounted || closing || !identical(active, connection)) return;
      monitor.receivedData();
      terminal.write(text);
      if (widget.terminalOnly) {
        if (tuiVisible != terminal.isUsingAltBuffer && widget.pickSession) {
          setState(() => tuiVisible = terminal.isUsingAltBuffer);
        }
        return;
      }
      final header = mobileHeader;
      final appeared = header && !hasHeader;
      if (header != hasHeader) setState(() => hasHeader = header);
      if (alternate != terminal.isUsingAltBuffer) {
        alternate = terminal.isUsingAltBuffer;
        ++screenGeneration;
        detectionRetry?.cancel();
        if (!alternate) {
          browseRequested = false;
          setState(() => herdrSession = null);
          viewport.value = null;
          rememberSession(null);
        } else {
          unawaited(detectHerdr(active, screenGeneration));
        }
      } else if (appeared && herdrSession == null) {
        unawaited(detectHerdr(active, screenGeneration));
      }
    }

    return display;
  }

  void onShellReady(ShellConnection active, {required bool firstLogin}) {
    unawaited(saveEndpoint(firstLogin));
    unawaited(openPendingLink());
    if (!widget.terminalOnly && widget.herdr && !active.supportsHerdr) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'SSH connected. Herdr can still show tabs and alerts. Advanced controls require Python 3.9+ and a writable home.',
          ),
        ),
      );
    }
    if (active.supportsHerdr && widget.discoverPeers) {
      unawaited(refreshTailnetHosts(active));
    }
  }

  @override
  void dispose() {
    NotificationLinks.pending.removeListener(linkChanged);
    linkDeadline?.cancel();
    if (nativeKeyboard) {
      keyboard.setMethodCallHandler(null);
      unawaited(keyboard.invokeMethod<bool>('hide', terminalId));
    }
    terminal.onOutput = null;
    terminal.onResize = null;
    networkChanges?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    retryTimer?.cancel();
    detectionRetry?.cancel();
    heartbeat?.pause();
    connection?.close();
    viewport.dispose();
    keys.dispose();
    focus.dispose();
    super.dispose();
  }

  void back() => Navigator.pop(context, wasConnected);

  bool get mobileHeader {
    if (!terminal.isUsingAltBuffer || terminal.buffer.height < 2) return false;
    final width = terminal.viewWidth;
    if (width < 10) return false;
    return [0, 1].any((i) {
      final cells = terminal.buffer.lines[i].getText(width - 10, width);
      return cells.contains('│') &&
          cells.replaceAll('│', '').trim() == 'switch';
    });
  }

  void scrollHerdr(double pixels, Offset anchor) {
    final render = view.currentState?.renderTerminal;
    if (render == null || !live) return;
    scrollRemainder += pixels;
    final lines = (scrollRemainder / render.lineHeight).truncate();
    scrollRemainder -= lines * render.lineHeight;
    final cell = render.getCellOffset(render.globalToLocal(anchor));
    for (var i = 0; i < min(lines.abs(), 8); i++) {
      final up = lines > 0;
      terminal.mouseInput(
        up ? TerminalMouseButton.wheelUp : TerminalMouseButton.wheelDown,
        TerminalMouseButtonState.down,
        cell,
      );
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        closing = true;
        if (wasConnected) rememberSession(null);
      }
    },
    child: buildShell(context, widget.endpoint, widget.prefs),
  );

  /// Holds Ctrl for the next typed key, bringing the keyboard back to type it.
  void toggleControl(bool keyboardOpen) {
    resetKeyboard();
    setState(() => ctrl = !ctrl);
    if (ctrl && !keyboardOpen) toggleKeyboard(false);
  }
}
