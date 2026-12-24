part of 'herdr_navigation.dart';

class HerdrPane {
  HerdrPane(Map data)
    : id = data['id'],
      label = data['label'],
      active = data['active'] == true,
      center = (data['center'] as num?)?.toDouble(),
      state = data['state'] ?? 'unknown';
  final String id, label, state;
  final bool active;
  final double? center;
}

class HerdrAgent {
  const HerdrAgent(
    this.name,
    this.state, {
    this.paneId,
    this.changed,
    this.finished,
  });
  HerdrAgent.parse(Map data)
    : this(
        data['name'],
        data['state'],
        paneId: data['paneId'],
        changed: data['changed'] as int?,
        finished: data['finished'] as int?,
      );
  final String? paneId;

  /// Herdr's session-wide counters: the last status change and, while the
  /// agent rests after completed work, that completion. Older hosts omit both.
  final int? changed, finished;
  static const priority = ['blocked', 'working', 'done', 'idle', 'unknown'];
  bool get isActive => state == 'working' || state == 'blocked';

  /// Done means finished and not yet viewed. Idle after a completed turn is
  /// finished and viewed. Idle without one never finished work here.
  bool get isFinished =>
      state == 'done' || (state == 'idle' && finished != null);
  final String name, state;

  String get activity => switch (state) {
    'working' => 'Working',
    'blocked' => 'Blocked',
    'idle' => 'Idle',
    'done' => 'Done',
    _ => 'Unknown',
  };
  Color color(BuildContext context) => switch (state) {
    'working' => context.colors.live,
    'blocked' => context.colors.warning,
    'done' => context.colors.success,
    _ => context.colors.subtle,
  };
  IconData get icon => switch (state) {
    'working' => Icons.bolt_rounded,
    'blocked' => Icons.pan_tool_outlined,
    'done' => Icons.check_circle_outline_rounded,
    'idle' => Icons.pause_circle_outline_rounded,
    _ => Icons.terminal_rounded,
  };
}

class HerdrTab {
  HerdrTab(Map data)
    : panes = [for (final p in data['panes'] ?? []) HerdrPane(p as Map)],
      columns = (data['columns'] as int? ?? 1).clamp(1, 4),
      zoomed = data['zoomed'] == true,
      id = data['id'],
      workspaceId = data['workspaceId'],
      workspace = data['workspace'],
      label = data['label'],
      folder = data['folder'],
      _agent = data['agent'],
      agents = [
        if (data['agents'] case final List list)
          for (final a in list) HerdrAgent.parse(a as Map)
        else if ((data['agent'] as String).isNotEmpty)
          HerdrAgent(data['agent'], data['state']),
      ],
      _reported = data['state'],
      number = data['number'];
  final String id, workspaceId, workspace, label, folder, _agent, _reported;
  final int number, columns;
  final List<HerdrAgent> agents;
  final List<HerdrPane> panes;
  final bool zoomed;
  HerdrPane? get focused => panes.where((p) => p.active).firstOrNull;
  // Background panes can need attention while the focused pane is idle.
  // Use the tab summary when older snapshots omit individual states.
  late final HerdrAgent rollup = _summary();
  String get state => rollup.state;
  String get agent => rollup.name;

  HerdrAgent _summary() {
    final states = {for (final pane in panes) pane.state};
    final known = states.any((s) => s != 'unknown')
        ? states
        : {for (final a in agents) a.state};
    final status =
        HerdrAgent.priority
            .where((s) => s != 'unknown' && known.contains(s))
            .firstOrNull ??
        _reported;
    return agents.where((a) => a.state == status).firstOrNull ??
        HerdrAgent(_agent, status);
  }

  String get activity =>
      state == 'unknown' && agents.isEmpty ? 'Shell' : rollup.activity;
  Color color(BuildContext context) => rollup.color(context);
  String get location => [
    'Tab $number',
    if (folder.isNotEmpty && label != folder) folder,
  ].join(' · ');
  String get detail => [
    location,
    activity,
    for (final a in agents) '${a.name} ${a.activity}',
  ].join(' · ');
}

class HerdrTabs {
  HerdrTabs.parse(String data) {
    final map = jsonDecode(data) as Map;
    active = map['active'];
    generation = map['generation'];
    tabs = [for (final row in map['tabs']) HerdrTab(row as Map)];
  }
  late final String? active, generation;
  late final List<HerdrTab> tabs;
  late final List<HerdrAgentRow> agents = [
    for (final tab in tabs)
      for (final agent in tab.agents) (tab: tab, agent: agent),
  ];
  late final activeAgents = agents.where((row) => row.agent.isActive).length;
  HerdrTab? get current => tabs.where((tab) => tab.id == active).firstOrNull;

  /// The Agents list in reading order. Agents that need input or are working
  /// keep their tab order, so rows hold still while you read. Finished and
  /// idle agents come newest first.
  late final List<({String title, List<HerdrAgentRow> rows})> sections = [
    for (final (title, rows) in [
      ('Needs input', agents.where((r) => r.agent.state == 'blocked')),
      ('Working', agents.where((r) => r.agent.state == 'working')),
      ('Recently finished', _newest(agents.where((r) => r.agent.isFinished))),
      (
        'Idle',
        _newest(agents.where((r) => !r.agent.isActive && !r.agent.isFinished)),
      ),
    ])
      if (rows.isNotEmpty) (title: title, rows: rows.toList()),
  ];

  static Iterable<HerdrAgentRow> _newest(Iterable<HerdrAgentRow> rows) {
    int recency(HerdrAgentRow row) =>
        row.agent.finished ?? row.agent.changed ?? -1;
    // List.sort is not stable. Break ties by tab order.
    final ranked = rows.indexed.toList()
      ..sort((a, b) {
        final order = recency(b.$2).compareTo(recency(a.$2));
        return order != 0 ? order : a.$1.compareTo(b.$1);
      });
    return [for (final (_, row) in ranked) row];
  }
}

typedef HerdrAgentRow = ({HerdrTab tab, HerdrAgent agent});
