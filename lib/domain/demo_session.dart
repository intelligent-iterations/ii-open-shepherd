import 'dart:convert';

/// Everything in a demo lives for one route. Only catalog identifiers can
/// leave this object in a notification. Typed prompts never do.
enum DemoReply {
  tests(
    'All 18 tests passed. The empty cart now shows a link back to the catalog.',
    'flutter test test/cart',
    '00:02 +18: All tests passed!',
  ),
  review(
    'I found a missing retry on timeout and added a regression test.',
    'git diff --stat',
    '2 files changed, 14 insertions(+)',
  ),
  summary(
    'The checkout fix and receipt preview are ready. The release notes still need review.',
    'git log -2 --oneline',
    'c76f1a3 Fix cart state\n81d29ec Preview receipts',
  ),
  docs(
    'I added a quick start and checked the links. All 23 examples are reachable.',
    'npm run check-links',
    '23 links checked, 0 broken',
  ),
  build(
    'The preview build passed. The bundle is 12 KB smaller after removing unused icons.',
    'npm run build',
    'dist/index.js   84 kB   (-12 kB)',
  ),
  search(
    'Search now ignores accents. Both cafe and café return the same three results.',
    'dart test test/search_test.dart',
    '+6: All tests passed!',
  );

  const DemoReply(this.text, this.command, this.output);
  final String text, command, output;

  static DemoReply choose(String prompt, DemoReply fallback) {
    final input = prompt.toLowerCase();
    if (input.contains('test')) return tests;
    if (input.contains('review') || input.contains('fix')) return review;
    if (input.contains('build')) return build;
    if (input.contains('doc')) return docs;
    if (input.contains('search')) return search;
    if (input.contains('status') || input.contains('summar')) return summary;
    return fallback;
  }
}

enum DemoAgent {
  cart('Storefront', 'Checkout', 'Cart', 'Nova', DemoReply.tests),
  receipt('Storefront', 'Checkout', 'Receipts', 'Iris', DemoReply.review),
  lookup('Storefront', 'Search', 'Results', 'Sage', DemoReply.search),
  guide('Website', 'Quick start', 'Guide', 'Pip', DemoReply.docs),
  bundle('Website', 'Preview', 'Build', 'Ash', DemoReply.build);

  const DemoAgent(this.workspace, this.tab, this.pane, this.name, this.task);
  final String workspace, tab, pane, name;
  final DemoReply task;
}

class DemoTarget {
  const DemoTarget(this.agent, this.reply);
  final DemoAgent agent;
  final DemoReply reply;
  static const prefix = 'demo.v1/';
  String get payload => '$prefix${agent.name}/${reply.name}';

  static DemoTarget? parse(String payload) {
    for (final agent in DemoAgent.values) {
      for (final reply in DemoReply.values) {
        final target = DemoTarget(agent, reply);
        if (target.payload == payload) return target;
      }
    }
    return null;
  }
}

class DemoPane {
  DemoPane(this.agent, {int Function()? tick}) : _tick = tick ?? _counter();
  final DemoAgent agent;
  String state = 'blocked';

  /// Session-wide order of status changes and finished turns, as Herdr reports.
  final int Function() _tick;
  int changed = 0;
  int? finished;
  static int Function() _counter() {
    var value = 0;
    return () => ++value;
  }

  String draft = '';
  DemoTarget? pending;
  DateTime? due;
  String get activity => switch (state) {
    'working' => 'Running',
    'blocked' => 'Awaiting input',
    _ => 'Completed',
  };

  final _output = <String>[];
  String get transcript => _output.join();
  void _line(String line, int color) {
    _output.add('\x1b[${color}m${line.replaceAll('\n', '\r\n')}\x1b[0m\r\n');
    if (_output.length > 100) _output.removeAt(0);
  }

  DemoTarget start(String message, DemoReply reply, DateTime deadline) {
    final safe = message.replaceAll(RegExp(r'[\x00-\x1f\x7f-\x9f]'), ' ');
    _line('\n> $safe', 36);
    _line('\$ ${reply.command}', 90);
    state = 'working';
    changed = _tick();
    finished = null;
    due = deadline;
    return pending = DemoTarget(agent, reply);
  }

  void finish(DemoReply reply) {
    _line(reply.output, 90);
    _line('${agent.name}  ${reply.text}', 32);
    pending = null;
    due = null;
    state = 'done';
    finished = changed = _tick();
  }
}

class DemoSession {
  DemoSession(DateTime now) {
    for (final p in panes.values) {
      final a = p.agent;
      focused.putIfAbsent(a.tab, () => a);
      p._line('~/${a.workspace.toLowerCase()}  git:main', 36);
      if (a == DemoAgent.cart) {
        p._line('\$ git diff --stat\n lib/cart.dart | 8 ++++++--', 90);
        p._line(
          'Nova  The empty cart used to show a blank screen. I added a link back to the catalog. Run the tests?',
          33,
        );
      } else if (a == DemoAgent.guide) {
        p._line(
          'Pip  I drafted the setup guide. Should I check the links?',
          33,
        );
      } else {
        p.start(
          a == DemoAgent.receipt ? 'Review receipt retries' : 'Check ${a.tab}',
          a.task,
          now.add(const Duration(seconds: 15)),
        );
        if (a != DemoAgent.receipt) p.finish(a.task);
      }
    }
  }

  var _order = 0;
  late final panes = {
    for (final a in DemoAgent.values) a: DemoPane(a, tick: () => ++_order),
  };
  final focused = <String, DemoAgent>{};
  DemoAgent agent = DemoAgent.cart;
  DemoPane get current => panes[agent]!;
  Iterable<DemoAgent> inTab(String tab) =>
      panes.keys.where((a) => a.tab == tab);

  void select(DemoAgent a) {
    agent = focused[a.tab] = a;
  }

  void open(DemoTarget target, {required bool cold}) {
    select(target.agent);
    if (cold || current.pending?.payload == target.payload) {
      current.finish(target.reply);
    }
  }

  void advance(DateTime now) {
    for (final pane in panes.values) {
      if (pane.due != null && !pane.due!.isAfter(now)) {
        pane.finish(pane.pending!.reply);
      }
    }
  }

  String snapshot() => jsonEncode({
    'active': agent.tab,
    'generation': 'demo',
    'tabs': [
      for (final (index, a) in focused.values.indexed)
        {
          'id': a.tab,
          'number': index + 1,
          'label': a.tab,
          'workspaceId': a.workspace,
          'workspace': a.workspace,
          'folder': a.workspace.toLowerCase(),
          'agent': a.name,
          'state': panes[a]!.state,
          'agents': [
            for (final other in inTab(a.tab))
              {
                'name': other.name,
                'paneId': other.pane,
                'state': panes[other]!.state,
                'changed': panes[other]!.changed,
                'finished': panes[other]!.finished,
              },
          ],
          'panes': [
            for (final other in inTab(a.tab))
              {
                'id': other.pane,
                'label': other.pane,
                'active': a == other,
                'state': panes[other]!.state,
              },
          ],
        },
    ],
  });
}
