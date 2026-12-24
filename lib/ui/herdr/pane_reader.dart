part of 'herdr_navigation.dart';

/// A point-in-time view. Dragging or selecting text never delivers input to SSH.
class _PaneReader extends StatefulWidget {
  const _PaneReader({
    required this.label,
    required this.pane,
    required this.read,
  });
  final String label, pane;
  final Future<Map<String, dynamic>> Function(int lines) read;
  @override
  State<_PaneReader> createState() => _PaneReaderState();
}

class _PaneReaderState extends State<_PaneReader> {
  final scroll = ScrollController();
  List<String> lines = [];
  String filter = '';
  bool loading = false, failed = false;
  int count = 300;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load([int? limit]) async {
    if (loading) return;
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final requested = limit ?? count;
      final result = await widget.read(requested);
      final text = result['text'] as String;
      if (!mounted) return;
      setState(() {
        lines = const LineSplitter()
            .convert(text.trimRight())
            .reversed
            .toList();
        count = requested;
      });
    } catch (_) {
      if (mounted) setState(() => failed = true);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final compact = MediaQuery.sizeOf(context).height - keyboard < 300;
    final visible = filter.isEmpty
        ? lines
        : lines.where((l) => l.toLowerCase().contains(filter)).toList();
    return FractionallySizedBox(
      heightFactor: .96,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            children: [
              if (!compact)
                ListTile(
                  title: Text(widget.label, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Recent output · ${widget.pane}'),
                  leading: IconButton(
                    tooltip: 'Close reader',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  trailing: IconButton(
                    tooltip: 'Refresh output',
                    icon: const Icon(Icons.refresh),
                    onPressed: loading ? null : () => load(),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  autocorrect: false,
                  enableSuggestions: false,
                  enableIMEPersonalizedLearning: false,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: keyboard == 0
                        ? null
                        : IconButton(
                            tooltip: 'Dismiss keyboard',
                            onPressed: () => FocusScope.of(context).unfocus(),
                            icon: const Icon(Icons.keyboard_hide_rounded),
                          ),
                    hintText: 'Filter lines',
                  ),
                  onChanged: (s) {
                    if (scroll.hasClients) scroll.jumpTo(0);
                    setState(() => filter = s.toLowerCase());
                  },
                ),
              ),
              if (loading) const LinearProgressIndicator(),
              if (failed)
                Text(
                  'Could not refresh this pane.',
                  style: TextStyle(color: context.colors.error),
                ),
              Expanded(
                child: visible.isEmpty
                    ? Center(
                        child: Text(
                          loading
                              ? 'Reading\u2026'
                              : filter.isEmpty
                              ? 'No output yet'
                              : 'No matching lines',
                        ),
                      )
                    : Scrollbar(
                        controller: scroll,
                        child: SelectionArea(
                          child: ListView.builder(
                            key: const ValueKey('pane-history'),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            controller: scroll,
                            reverse: true,
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: visible.length,
                            itemBuilder: (_, i) => Text(
                              visible[i],
                              style: TextStyle(
                                fontFamily: monoFamily,
                                fontSize: 14,
                                height: 1.45,
                                color: context.colors.text,
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
              if (!compact)
                Row(
                  children: [
                    Expanded(
                      child: count == 300
                          ? TextButton(
                              onPressed: loading ? null : () => load(1500),
                              child: const Text('Load more history'),
                            )
                          : const Padding(
                              padding: EdgeInsets.only(left: 16),
                              child: Text('Up to 1,500 lines'),
                            ),
                    ),
                    TextButton.icon(
                      onPressed: () => scroll.hasClients
                          ? scroll.animateTo(
                              0,
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOut,
                            )
                          : null,
                      icon: const Icon(Icons.south_rounded),
                      label: const Text('Latest'),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
