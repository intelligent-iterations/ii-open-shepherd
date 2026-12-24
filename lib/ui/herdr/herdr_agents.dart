part of 'herdr_navigation.dart';

/// The Agents list: what needs input, what is working, then finished and
/// idle agents newest first.
extension _AgentRows on _TabPickerState {
  List<Widget> agentRows() => [
    for (final section in widget.layout.sections)
      if ([
            for (final row in section.rows)
              if (describe(row) case final line when line.matches(query))
                (row: row, line: line),
          ]
          case final rows when rows.isNotEmpty) ...[
        // Idle agents never finished work here. Keep them a tap away.
        if (section.title == 'Idle' && query.isEmpty)
          _SectionHeader(
            section.title,
            rows.length,
            expanded: showIdle,
            onToggle: toggleIdle,
          )
        else
          _SectionHeader(section.title, rows.length),
        if (section.title != 'Idle' || showIdle || query.isNotEmpty)
          for (final (:row, :line) in rows) agentRow(row.tab, row.agent, line),
      ],
  ];

  /// Most agents share a name, so the tab names the row. A pane the user
  /// labelled names its own row.
  _AgentLine describe(HerdrAgentRow row) {
    final (:tab, :agent) = row;
    // The agent list is sorted by status. Its indices are not pane indices.
    final pane = tab.panes.where((p) => p.id == agent.paneId).firstOrNull;
    final named = pane != null && pane.label != agent.name;
    return (
      pane: pane,
      title: named ? pane.label : tab.label,
      location: {
        if (agent.state == 'unknown') 'Status unknown',
        tab.workspace,
        if (named) tab.label,
        if (!named && pane != null && tab.panes.length > 1)
          'Pane ${tab.panes.indexOf(pane) + 1}',
        agent.name,
      }.join(' · '),
    );
  }

  Widget agentRow(HerdrTab tab, HerdrAgent agent, _AgentLine line) {
    final (:pane, :title, :location) = line;
    final unread = agent.state == 'done';
    return ListTile(
      key: pane == null ? null : ValueKey(pane.id),
      contentPadding: const EdgeInsets.only(left: 10),
      leading: _StatusIcon(
        agent,
        unread: unread,
        icon: agent.isFinished ? Icons.check_circle_outline_rounded : null,
      ),
      title: _RowTitle(title, quiet: !agent.isActive && !unread),
      subtitle: Text(
        location,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: context.colors.subtle),
      ),
      trailing: enabled && pane != null
          ? IconButton(
              tooltip: 'Review output · ${pane.label}',
              onPressed: working ? null : () => review(pane.id, title),
              color: context.colors.subtle,
              iconSize: 20,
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

typedef _AgentLine = ({HerdrPane? pane, String title, String location});

extension on _AgentLine {
  bool matches(String query) =>
      '$title $location'.toLowerCase().contains(query);
}

class _SectionHeader extends StatelessWidget {
  _SectionHeader(this.title, this.count, {this.expanded, this.onToggle})
    : super(key: ValueKey('agents:$title'));
  final String title;
  final int count;
  final bool? expanded;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: 13,
      letterSpacing: .2,
      color: context.colors.subtle,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final label = Padding(
      padding: onToggle == null
          ? const EdgeInsets.fromLTRB(12, 18, 12, 4)
          : const EdgeInsets.symmetric(horizontal: 12),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: onToggle == null ? 0 : 44),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '$count',
                    style: style.copyWith(color: context.colors.muted),
                  ),
                ],
              ),
            ),
            if (onToggle != null)
              AnimatedRotation(
                turns: expanded == true ? .5 : 0,
                duration: const Duration(milliseconds: 180),
                child: Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: context.colors.subtle,
                ),
              ),
          ],
        ),
      ),
    );
    return Semantics(
      header: true,
      button: onToggle != null,
      expanded: expanded,
      label: '$title, $count',
      excludeSemantics: true,
      child: onToggle == null
          ? label
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onToggle,
                child: label,
              ),
            ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon(this.agent, {this.unread = false, this.icon});
  final HerdrAgent agent;
  final bool unread;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = agent.color(context);
    final box = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: color.withValues(alpha: .12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Icon(
          icon ?? agent.icon,
          size: 21,
          color: color,
          semanticLabel: unread
              ? 'Finished, new'
              : agent.isFinished
              ? 'Finished'
              : agent.activity,
        ),
      ),
    );
    if (!unread) return box;
    // One quiet cue for unseen work, like an unread message.
    return Badge(
      smallSize: 9,
      backgroundColor: context.colors.accent,
      offset: const Offset(1, -1),
      child: box,
    );
  }
}
