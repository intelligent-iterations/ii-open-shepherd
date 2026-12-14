part of 'herdr_navigation.dart';

class _TabPicker extends StatefulWidget {
  const _TabPicker({
    super.key,
    required this.layout,
    required this.action,
    required this.onSelectPane,
    required this.reload,
    required this.startOnAgents,
    required this.flat,
    required this.setFlat,
  });
  final HerdrAction? action;
  final ValueChanged<String>? onSelectPane;
  final Future<HerdrTabs?> Function() reload;
  final HerdrTabs layout;
  final bool startOnAgents, flat;
  final ValueChanged<bool> setFlat;

  @override
  State<_TabPicker> createState() => _TabPickerState();
}

class _TabPickerState extends State<_TabPicker> {
  late bool agents = widget.startOnAgents;
  late bool flat = widget.flat;
  bool showAll = false;
  String? workspaceId;
  String? expandedTab;
  final search = TextEditingController();
  String get query => search.text.trim().toLowerCase();
  bool working = false;
  String? error;

  void markBusy(bool value, [String? reason]) => setState(() {
    working = value;
    error = reason;
  });

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_TabPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (workspaceId != null &&
        !widget.layout.tabs.any((t) => t.workspaceId == workspaceId)) {
      workspaceId = null;
      expandedTab = null;
      search.clear();
    }
  }

  void navigate(VoidCallback change, {bool keepQuery = false}) {
    FocusScope.of(context).unfocus();
    if (!keepQuery) search.clear();
    setState(() {
      expandedTab = null;
      change();
    });
  }

  void togglePanes(String id) => setState(() {
    expandedTab = expandedTab == id ? null : id;
  });

  void changeView() {
    navigate(() {
      workspaceId = null;
      flat = !flat;
    });
    widget.setFlat(flat);
  }

  void focusPane(HerdrPane pane) => send(widget.layout.generation!, {
    'action': 'pane.focus',
    'target': pane.id,
  }, dismiss: true);

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final selected = layout.tabs
        .where((t) => t.workspaceId == workspaceId)
        .firstOrNull;
    final root = !flat && selected == null;
    final heading = agents
        ? (showAll ? 'All agents' : 'Active agents')
        : selected?.workspace ?? (flat ? 'All tabs' : 'Workspaces');
    final compact =
        MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        365;
    final switchLabel = flat ? 'Workspaces' : 'All tabs';
    final switchIcon = Icon(
      flat ? Icons.folder_outlined : Icons.view_list_outlined,
    );
    final rows = agents ? agentRows() : tabRows(root);
    final canSearch =
        search.text.isNotEmpty ||
        (agents
            ? layout.agents.length > 6
            : root
            ? layout.tabs.length > 6
            : rows.length > 6);
    final canReview =
        !agents &&
        enabled &&
        query.isEmpty &&
        (selected == null ||
            selected.workspaceId == layout.current?.workspaceId);
    return FractionallySizedBox(
      heightFactor: keyboard > 0 || MediaQuery.sizeOf(context).height < 500
          ? 1
          : .88,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 8, 12, keyboard),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SegmentedButton<bool>(
                      expandedInsets: EdgeInsets.zero,
                      showSelectedIcon: false,
                      segments: [
                        const ButtonSegment(value: false, label: Text('Tabs')),
                        ButtonSegment(
                          value: true,
                          label: Text('Agents · ${layout.activeAgents}'),
                        ),
                      ],
                      selected: {agents},
                      onSelectionChanged: working
                          ? null
                          : (s) => navigate(() => agents = s.single),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close tab list',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (working) const LinearProgressIndicator(),
              Expanded(
                child: ListView(
                  key: ValueKey((agents, flat, workspaceId, showAll)),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  children: [
                    Row(
                      children: [
                        if (!agents && selected != null)
                          IconButton(
                            tooltip: 'Back to workspaces',
                            onPressed: () => navigate(() => workspaceId = null),
                            icon: const Icon(Icons.arrow_back_rounded),
                          ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 14,
                            ),
                            child: Text(
                              heading,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ),
                        if (agents)
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () =>
                                    navigate(() => showAll = !showAll),
                                child: Text(
                                  showAll ? 'Active only' : 'Show all',
                                ),
                              ),
                            ),
                          )
                        else ...[
                          if (compact || selected != null)
                            IconButton(
                              tooltip: switchLabel,
                              onPressed: changeView,
                              icon: switchIcon,
                            )
                          else
                            TextButton.icon(
                              onPressed: changeView,
                              icon: switchIcon,
                              label: Text(switchLabel),
                            ),
                          if (enabled && root)
                            IconButton(
                              tooltip: 'New workspace',
                              onPressed: working
                                  ? null
                                  : () => create('workspace'),
                              icon: const Icon(
                                Icons.create_new_folder_outlined,
                              ),
                            ),
                          if (enabled &&
                              !root &&
                              (selected ?? layout.current) != null)
                            IconButton(
                              tooltip: 'New tab',
                              onPressed: working
                                  ? null
                                  : () => create(
                                      'tab',
                                      (selected ?? layout.current)!.workspaceId,
                                    ),
                              icon: const Icon(Icons.add_rounded),
                            ),
                        ],
                      ],
                    ),
                    if (error != null)
                      Text(
                        error!,
                        style: const TextStyle(color: Obsidian.love),
                      ),
                    if (agents) _AgentCounts(layout: layout),
                    if (canSearch)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: search,
                          autocorrect: false,
                          enableSuggestions: false,
                          enableIMEPersonalizedLearning: false,
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: agents
                                ? 'Find an agent or tab'
                                : root
                                ? 'Find a workspace or tab'
                                : 'Find a tab',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () => setState(search.clear),
                                    icon: const Icon(Icons.clear),
                                  ),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(22),
                        child: Text(
                          query.isNotEmpty
                              ? 'No matches'
                              : agents
                              ? (showAll
                                    ? 'No agents in this session'
                                    : 'No active agents')
                              : (root ? 'No workspaces' : 'No tabs'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ...rows,
                    if (canReview)
                      if (layout.current?.focused case final pane?)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: working
                                ? null
                                : () => review(pane.id, pane.label),
                            icon: const Icon(Icons.subject_rounded),
                            label: const Text('Review output'),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
