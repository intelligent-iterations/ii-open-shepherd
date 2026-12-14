part of 'herdr_navigation.dart';

extension _PickerRows on _TabPickerState {
  bool matches(HerdrTab tab) =>
      query.isEmpty ||
      [
        tab.workspace,
        tab.label,
        tab.detail,
        for (final p in tab.panes) p.label,
      ].any((value) => value.toLowerCase().contains(query));

  List<Widget> tabRows(bool root) {
    final layout = widget.layout;
    final tabs = [
      ?layout.current,
      ...layout.tabs.where((t) => t.id != layout.active),
    ];
    if (!root) {
      return [
        for (final tab in tabs)
          if ((flat || tab.workspaceId == workspaceId) && matches(tab))
            tabRow(tab),
      ];
    }
    final groups = <String, List<HerdrTab>>{};
    for (final tab in tabs) {
      (groups[tab.workspaceId] ??= []).add(tab);
    }
    // Keep the complete workspace for counts and close confirmations even
    // when only one of its children matches the query.
    return [
      for (final group in groups.values)
        if (group.any(matches)) workspaceRow(group),
    ];
  }

  Widget workspaceRow(List<HerdrTab> tabs) {
    final first = tabs.first;
    final selected = first.workspaceId == widget.layout.current?.workspaceId;
    final agents = tabs.expand((tab) => tab.agents);
    final blocked = agents.where((a) => a.state == 'blocked').length;
    final workingCount = agents.where((a) => a.state == 'working').length;
    return ListTile(
      key: ValueKey(first.workspaceId),
      selected: selected,
      selectedTileColor: Obsidian.overlay,
      contentPadding: const EdgeInsets.only(left: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      leading: Icon(
        selected ? Icons.folder_open_rounded : Icons.folder_outlined,
      ),
      title: _RowTitle(first.workspace),
      subtitle: Text(
        [
          '${tabs.length} ${tabs.length == 1 ? "tab" : "tabs"}',
          if (blocked > 0) '$blocked blocked',
          if (workingCount > 0) '$workingCount working',
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (enabled)
            IconButton(
              tooltip: 'Workspace actions · ${first.workspace}',
              icon: const Icon(Icons.more_horiz_rounded),
              onPressed: working
                  ? null
                  : () => manage(
                      'workspace',
                      first.workspaceId,
                      first.workspace,
                      [
                        for (final tab in tabs)
                          for (final pane in tab.panes) pane.id,
                      ],
                    ),
            ),
          const Icon(Icons.chevron_right_rounded),
        ],
      ),
      onTap: working
          ? null
          : () => navigate(
              () => workspaceId = first.workspaceId,
              keepQuery: !first.workspace.toLowerCase().contains(query),
            ),
    );
  }

  Widget tabRow(HerdrTab tab) {
    final current = tab.id == widget.layout.active;
    final expanded = expandedTab == tab.id;
    return Column(
      key: ValueKey(tab.id),
      children: [
        ListTile(
          contentPadding: const EdgeInsets.only(left: 10),
          selected: current,
          selectedTileColor: Obsidian.overlay,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          leading: _StatusIcon(tab.rollup),
          title: _RowTitle(tab.label),
          subtitle: _Detail(
            stacked: flat,
            status: tab.activity,
            color: tab.color,
            location: [if (flat) tab.workspace, tab.location].join(' · '),
          ),
          trailing: enabled
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (tab.panes.isNotEmpty)
                      IconButton(
                        tooltip:
                            '${expanded ? "Hide" : "Show"} panes · ${tab.label}',
                        onPressed: working ? null : () => togglePanes(tab.id),
                        icon: Badge.count(
                          isLabelVisible: tab.panes.length > 1,
                          count: tab.panes.length,
                          backgroundColor: Obsidian.highlightHigh,
                          textColor: Obsidian.text,
                          child: Icon(
                            expanded
                                ? Icons.expand_less
                                : Icons.vertical_split_outlined,
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Tab actions · ${tab.label}',
                      icon: const Icon(Icons.more_horiz_rounded),
                      onPressed: working
                          ? null
                          : () => manage('tab', tab.id, tab.label, [
                              for (final pane in tab.panes) pane.id,
                            ]),
                    ),
                  ],
                )
              : current
              ? const Icon(Icons.check_rounded)
              : null,
          onTap: working ? null : () => Navigator.pop(context, tab.id),
        ),
        if (enabled && expanded)
          for (final pane in tab.panes)
            _PaneRow(
              pane: pane,
              current: current && pane.active,
              onTap: working ? null : () => focusPane(pane),
              onMore: working
                  ? null
                  : () => manage('pane', pane.id, pane.label, [
                      pane.id,
                    ], zoomed: tab.zoomed && pane.active),
            ),
      ],
    );
  }

  List<Widget> agentRows() {
    final entries = widget.layout.agents;
    return [
      for (final state in HerdrAgent.priority)
        for (final row in entries)
          if (row.agent.state == state && (showAll || row.agent.isActive))
            ?agentRow(row.tab, row.agent),
    ];
  }

  Widget? agentRow(HerdrTab tab, HerdrAgent agent) {
    // The agent list is sorted by status. Its indices are not pane indices.
    final pane = tab.panes.where((p) => p.id == agent.paneId).firstOrNull;
    final title = pane != null && pane.label != agent.name
        ? '${agent.name} · ${pane.label}'
        : agent.name;
    final location = [
      tab.workspace,
      tab.label,
      if (pane != null && tab.panes.length > 1)
        'Pane ${tab.panes.indexOf(pane) + 1}',
    ].join(' · ');
    if (!'$title $location ${agent.activity}'.toLowerCase().contains(query)) {
      return null;
    }
    return ListTile(
      key: pane == null ? null : ValueKey(pane.id),
      contentPadding: const EdgeInsets.only(left: 10),
      leading: _StatusIcon(agent),
      title: _RowTitle(title),
      subtitle: _Detail(
        stacked: true,
        status: agent.activity,
        color: agent.color,
        location: location,
      ),
      trailing: enabled && pane != null
          ? IconButton(
              tooltip: 'Review output · ${pane.label}',
              onPressed: working ? null : () => review(pane.id, title),
              icon: const Icon(Icons.subject_rounded),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: working
          ? null
          : () {
              if (widget.onSelectPane != null && pane != null) {
                widget.onSelectPane!(pane.id);
                Navigator.pop(context);
              } else if (enabled && pane != null) {
                focusPane(pane);
              } else {
                Navigator.pop(context, tab.id);
              }
            },
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon(this.agent);
  final HerdrAgent agent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(10),
      color: agent.color.withValues(alpha: .12),
    ),
    child: Padding(
      padding: const EdgeInsets.all(7),
      child: Icon(agent.icon, size: 21, color: agent.color),
    ),
  );
}

class _RowTitle extends StatelessWidget {
  const _RowTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
  );
}

class _Detail extends StatelessWidget {
  const _Detail({
    required this.status,
    required this.color,
    required this.location,
    required this.stacked,
  });

  final String status, location;
  final Color color;
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final labels = [
      Text(
        status,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
      Text(
        location,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Obsidian.subtle),
      ),
    ];
    return stacked
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: labels)
        : Wrap(spacing: 8, children: labels);
  }
}

class _AgentCounts extends StatelessWidget {
  const _AgentCounts({required this.layout});
  final HerdrTabs layout;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final row in layout.agents) {
      counts.update(row.agent.state, (n) => n + 1, ifAbsent: () => 1);
    }
    if (counts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
      child: Wrap(
        spacing: 14,
        runSpacing: 6,
        children: [
          for (final state in HerdrAgent.priority)
            if (counts[state] case final n?)
              Text(
                '$n ${HerdrAgent('', state).activity}',
                style: TextStyle(color: HerdrAgent('', state).color),
              ),
        ],
      ),
    );
  }
}

class _PaneRow extends StatelessWidget {
  const _PaneRow({
    required this.pane,
    required this.current,
    required this.onTap,
    required this.onMore,
  });
  final HerdrPane pane;
  final bool current;
  final VoidCallback? onTap, onMore;
  @override
  Widget build(BuildContext context) {
    final state = HerdrAgent(pane.label, pane.state);
    return Padding(
      padding: const EdgeInsets.only(left: 34, right: 12),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Icon(
                      current
                          ? Icons.radio_button_checked_rounded
                          : Icons.subdirectory_arrow_right,
                      size: 18,
                      color: current ? Obsidian.foam : Obsidian.subtle,
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        pane.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (pane.state != 'unknown')
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Icon(
                          state.icon,
                          semanticLabel: state.activity,
                          color: state.color,
                          size: 16,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Pane actions · ${pane.id}',
            onPressed: onMore,
            icon: const Icon(Icons.more_vert),
          ),
        ],
      ),
    );
  }
}
