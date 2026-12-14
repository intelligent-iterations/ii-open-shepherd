import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/tailnet_host.dart';

enum DiscoveryChoice { find, manual }

/// The network browser starts only after a deliberate choice. Dismissing the
/// sheet leaves the normal login form available, including on remote networks.
Future<DiscoveryChoice?> showDiscoveryIntro(BuildContext context) async {
  final result = await showModalBottomSheet<DiscoveryChoice>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 480),
    builder: (sheet) {
      final theme = Theme.of(sheet);
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Icon(
                      Icons.wifi_find_rounded,
                      size: 32,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Semantics(
                header: true,
                child: Text(
                  'Find your SSH server?',
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Open Shepherd can look for computers that share SSH on your Wi-Fi network. Choose one to fill in its address and port.',
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: 12),
              Text(
                'If your device asks for Local Network access, allow it to see nearby servers. You decide when to sign in.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
                onPressed: () => Navigator.pop(sheet, DiscoveryChoice.find),
                child: const Text(
                  'Find nearby servers',
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.pop(sheet, DiscoveryChoice.manual),
                child: const Text(
                  'Enter address manually',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
  return result;
}

typedef HostChoice = void Function(String host, int port);

class HostPicker extends StatefulWidget {
  const HostPicker({
    super.key,
    required this.onSelected,
    required this.tailnet,
    required this.browse,
  });
  final HostChoice onSelected;
  final bool browse;
  final List<TailnetHost> tailnet;

  @override
  State<HostPicker> createState() => _HostPickerState();
}

class _HostPickerState extends State<HostPicker> with WidgetsBindingObserver {
  static const channel = EventChannel('relay/sshHosts');
  StreamSubscription<dynamic>? browser;
  List<({String name, String host, int port})> nearby = [];
  bool discoveryFailed = false;
  bool waiting = true;
  Timer? hint;
  int generation = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh();
    if (state == AppLifecycleState.paused) {
      generation++;
      hint?.cancel();
      browser?.cancel();
      browser = null;
    }
  }

  Future<void> refresh() async {
    if (!widget.browse) return;
    hint?.cancel();
    final attempt = ++generation;
    await browser?.cancel();
    if (!mounted || attempt != generation) return;
    setState(() {
      discoveryFailed = false;
      waiting = true;
      nearby = [];
    });
    hint = Timer(const Duration(seconds: 8), () {
      if (mounted && attempt == generation) setState(() => waiting = false);
    });
    browser = channel.receiveBroadcastStream().listen(
      (event) {
        if (!mounted || attempt != generation) return;
        final list = [
          for (final entry in event as List)
            if (entry case {
              'name': String name,
              'host': String host,
              'port': int port,
            })
              (name: name, host: host, port: port),
        ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
        setState(() {
          nearby = list;
          discoveryFailed = false;
        });
      },
      onError: (_) {
        if (mounted && attempt == generation) {
          setState(() {
            discoveryFailed = true;
            nearby = [];
          });
        }
      },
    );
  }

  @override
  void dispose() {
    generation++;
    hint?.cancel();
    browser?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => !widget.browse && widget.tailnet.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'SSH hosts',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                if (widget.browse)
                  IconButton(
                    tooltip: 'Refresh hosts',
                    onPressed: refresh,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
              ],
            ),
            for (final peer in widget.tailnet)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.computer),
                title: Text(peer.name),
                subtitle: Text('Tailscale · ${peer.address}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onSelected(peer.address, 22),
              ),
            for (final service in nearby)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.wifi),
                title: Text(service.name),
                subtitle: Text('${service.host} · ${service.port}'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => widget.onSelected(service.host, service.port),
              ),
            if (widget.browse && nearby.isEmpty)
              Text(
                discoveryFailed
                    ? 'Could not search. Check Local Network access in Settings, then refresh or enter the address below.'
                    : waiting
                    ? 'Looking for SSH servers on this Wi-Fi network...'
                    : 'No servers found yet. Check that your computer advertises SSH on the same Wi-Fi network, or enter its address below.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
          ],
        );
}
