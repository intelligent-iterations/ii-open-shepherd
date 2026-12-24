import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/notifications/demo_alerts.dart';
import '../../data/notifications/local_alerts.dart';
import '../../data/notifications/notification_links.dart';
import '../../data/storage/device_storage.dart';
import '../../domain/endpoint.dart';
import '../../domain/tailnet_host.dart';
import '../core/paste_button.dart';
import '../core/theme.dart';
import '../demo/demo_page.dart';
import '../terminal/shell_page.dart';
import 'host_picker.dart';
import 'theme_page.dart';

part 'connect_widgets.dart';
part 'connection_form.dart';
part 'saved_connections.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.onThemeChanged});
  final ValueChanged<ShepherdTheme> onThemeChanged;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  final form = GlobalKey<FormState>();
  final address = TextEditingController();
  bool signingIn = false;
  final host = TextEditingController(),
      port = TextEditingController(text: '22'),
      user = TextEditingController(),
      secret = TextEditingController();
  SharedPreferences? prefs;
  List<SavedLogin> logins = [];
  bool startupAllowed = true, browse = false;
  bool remember = true, showAll = false, storageWarning = false;

  void update(VoidCallback action) => setState(action);

  String? keyText, keyName, error;
  Endpoint get selected => Endpoint(
    host.text.trim(),
    int.tryParse(port.text) ?? 22,
    user.text.trim(),
  );
  final choices = <String, bool>{};
  bool? draftMobileUI;
  bool option(String key) => choices[key] ?? prefs?.getBool(key) ?? false;

  bool get canSaveStartup =>
      remember ||
      logins.any((s) => s.matches(selected, prefs?.getString(selected.pinKey)));

  bool useKey = false, busy = false, showSecret = false;

  @override
  void initState() {
    super.initState();
    for (final controller in [host, port, user]) {
      controller.addListener(() => setState(() {}));
    }
    DemoLinks.pending.addListener(handleDemo);
    NotificationLinks.pending.addListener(handleLink);
    load();
  }

  final advancedSection = GlobalKey();
  bool advanced = false;
  bool demoOpen = false;

  void toggleAdvanced() {
    startupAllowed = false;
    FocusScope.of(context).unfocus();
    setState(() => advanced = !advanced);
    if (!advanced) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final section = advancedSection.currentContext;
      if (!mounted || !advanced || section == null) return;
      Scrollable.ensureVisible(
        section,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  void handleDemo() {
    if (!mounted || busy || demoOpen || DemoLinks.pending.value == null) return;
    startupAllowed = false;
    if (ModalRoute.of(context)?.isCurrent == true) openDemo();
  }

  Future<void> openDemo() async {
    if (busy || demoOpen) return;
    FocusScope.of(context).unfocus();
    setState(() {
      demoOpen = true;
      advanced = false;
      startupAllowed = false;
      browse = false;
    });
    final initial = DemoLinks.pending.value;
    DemoLinks.pending.value = null;
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => DemoPage(initial: initial)));
    if (mounted) setState(() => demoOpen = false);
  }

  void handleLink() {
    if (!mounted || busy || prefs == null) return;
    final target = NotificationLinks.pending.value;
    if (target != null) startupAllowed = false;
    if (target != null && target.matches(target.endpoint, prefs!)) {
      final ep = target.endpoint;
      selectHost(ep.host, ep.port, ep.user);
      choices[ep.pluginKey] = true;
    }
    setState(() {});
  }

  Future<void> load() async {
    try {
      final store = await SharedPreferences.getInstance();
      if (!mounted) return;
      widget.onThemeChanged(
        ShepherdTheme.fromId(store.get(ShepherdTheme.preferenceKey)),
      );
      setState(() {
        prefs = store;
        host.text = store.getString('host') ?? '';
        user.text = store.getString('user') ?? '';
        port.text = (store.getInt('port') ?? 22).toString();
        if (address.text.isEmpty) address.text = serverAddress;
      });
      handleLink();
      final last = selected;
      await LocalAlerts.initialize();
      if (!mounted) return;
      handleDemo();
      await refreshLogins();
      if (!mounted ||
          busy ||
          storageWarning ||
          secret.text.isNotEmpty ||
          keyText != null ||
          useKey ||
          choices.isNotEmpty ||
          !startupAllowed ||
          NotificationLinks.pending.value != null ||
          ModalRoute.of(context)?.isCurrent != true ||
          last.pluginKey != selected.pluginKey) {
        return;
      }
      if (!mobileUI(last) || !option(last.autoHerdrKey)) return;
      final pin = store.getString(last.pinKey);
      for (final login in logins) {
        if (login.matches(last, pin)) {
          await reconnect(login, startup: true);
          break;
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'Could not open saved host settings. Reopen the app to retry.',
        );
      }
    }
  }

  @override
  void dispose() {
    DemoLinks.pending.removeListener(handleDemo);
    NotificationLinks.pending.removeListener(handleLink);
    for (final c in [host, port, user, secret, address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> pickKey() async {
    try {
      final file = await const MethodChannel(
        'relay/keyPicker',
      ).invokeMapMethod<String, String>('open');
      if (file == null || !mounted) return;
      final text = file['text']!;
      if (!text.contains('PRIVATE KEY-----')) throw const FormatException();
      if (mounted) {
        setState(() {
          keyText = text;
          keyName = file['name'];
          error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              error = 'Choose an OpenSSH or PEM private key file under 64 KB.',
        );
      }
    }
  }

  String get serverAddress {
    if (host.text.isEmpty) return '';
    final name = host.text.contains(':') ? '[${host.text}]' : host.text;
    return port.text == '22' ? name : '$name:${port.text}';
  }

  void editServer() {
    FocusScope.of(context).unfocus();
    setState(() {
      signingIn = advanced = false;
      error = null;
      secret.clear();
      keyName = keyText = null;
      showSecret = useKey = false;
    });
  }

  Future<void> findNearby() async {
    FocusScope.of(context).unfocus();
    startupAllowed = false;
    if (browse) {
      setState(() => browse = false);
      return;
    }
    final store = prefs;
    if (store == null || busy) return;
    if (store.getBool('discoveryIntroSeen') != true) {
      final choice = await showDiscoveryIntro(context);
      if (!mounted || busy || demoOpen) return;
      try {
        await store.setBool('discoveryIntroSeen', true);
      } on Object {
        // Discovery still works if we cannot remember the explanation.
      }
      if (!mounted || choice != DiscoveryChoice.find || busy || demoOpen) {
        return;
      }
    }
    setState(() => browse = true);
  }

  void selectHost(String address, int sshPort, [String? login]) {
    setState(() {
      if (host.text != address ||
          port.text != sshPort.toString() ||
          (login != null && user.text != login)) {
        secret.clear();
        keyText = null;
        keyName = null;
      }
      if (login == null && host.text != address) user.clear();
      browse = false;
      host.text = address;
      port.text = sshPort.toString();
      if (login != null) user.text = login;
      this.address.text = serverAddress;
      signingIn = address.isNotEmpty && !busy;
      advanced = false;
      error = null;
    });
  }

  void pasteAddress(String? text) {
    if (busy) return;
    FocusScope.of(context).unfocus();
    startupAllowed = false;
    final address = text?.trim() ?? '';
    if (InternetAddress.tryParse(address) != null) {
      selectHost(address, 22);
      return;
    }
    try {
      final uri = Uri.parse(
        address.startsWith('ssh://') ? address : 'ssh://$address',
      );
      if (address.contains(RegExp(r'\s')) ||
          uri.host.isEmpty ||
          uri.host.contains(RegExp(r'[\s/@]')) ||
          uri.userInfo.contains('@') ||
          uri.userInfo.contains(':') ||
          uri.hasQuery ||
          uri.hasFragment ||
          uri.path.isNotEmpty ||
          (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
        throw const FormatException();
      }
      selectHost(
        uri.host,
        uri.hasPort ? uri.port : 22,
        uri.userInfo.isEmpty ? null : uri.userInfo,
      );
    } on FormatException {
      setState(() => error = 'Enter a hostname or IP.');
    }
  }

  Future<void> connect({bool tui = true}) async {
    if (busy || !signingIn || prefs == null || !form.currentState!.validate()) {
      return;
    }
    if (useKey && keyText == null) {
      setState(() => error = 'Choose a private key file first.');
      return;
    }
    final ep = Endpoint(
      host.text.trim(),
      int.parse(port.text),
      user.text.trim(),
    );
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await openShell(ep, secret.text, useKey ? keyText : null, tui: tui);
    } finally {
      if (mounted) finishConnection();
    }
  }

  void finishConnection() {
    setState(() => busy = false);
    handleLink();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !advanced && !signingIn,
      onPopInvokedWithResult: (popped, _) {
        if (popped || busy) return;
        if (advanced) {
          toggleAdvanced();
        } else if (signingIn) {
          editServer();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 500),
                    child: Form(
                      key: form,
                      child: SingleChildScrollView(
                        key: ValueKey(signingIn),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            header(context),
                            const SizedBox(height: 26),
                            ...fields(context),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              footer(context),
            ],
          ),
        ),
      ),
    );
  }
}
