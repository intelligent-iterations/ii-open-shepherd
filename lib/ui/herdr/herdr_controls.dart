part of 'herdr_navigation.dart';

extension _HerdrControls on _TabPickerState {
  bool get enabled => widget.action != null && widget.layout.generation != null;

  Future<String?> prompt(String title, String initial) async {
    var input = initial;
    final value = await showDialog<String>(
      context: context,
      builder: (dialog) {
        void submit() {
          final name = input.trim();
          if (name.isNotEmpty && !RegExp(r'[\x00-\x1f\x7f]').hasMatch(name)) {
            Navigator.pop(dialog, name);
          }
        }

        return AlertDialog(
          title: Text(title),
          content: TextFormField(
            initialValue: initial,
            onChanged: (text) => input = text,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(labelText: 'Name'),
            onFieldSubmitted: (_) => submit(),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Save')),
          ],
        );
      },
    );
    return value;
  }

  Future<void> manage(
    String kind,
    String id,
    String label,
    List<String> panes, {
    bool zoomed = false,
  }) async {
    if (!enabled || working) return;
    final generation = widget.layout.generation!;
    final choice = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      showDragHandle: true,
      builder: (menu) {
        Widget option(
          String action,
          String title,
          IconData icon, {
          bool danger = false,
        }) {
          final color = danger ? context.colors.error : context.colors.text;
          return ListTile(
            leading: Icon(icon, color: danger ? color : context.colors.accent),
            title: Text(title, style: TextStyle(color: color)),
            onTap: () => Navigator.pop(menu, action),
          );
        }

        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('${kind.toUpperCase()} · $id'),
                ),
                if (kind == 'pane')
                  option('read', 'Review output', Icons.subject_rounded),
                option(
                  'focus',
                  'Focus $kind',
                  Icons.center_focus_strong_rounded,
                ),
                if (kind == 'workspace')
                  option('tab', 'New tab', Icons.add_to_photos_outlined),
                if (kind == 'pane') ...[
                  option('right', 'Split right', Icons.vertical_split_rounded),
                  option('down', 'Split down', Icons.horizontal_split_rounded),
                  option(
                    'zoom',
                    zoomed ? 'Show all panes' : 'Zoom pane',
                    Icons.aspect_ratio_rounded,
                  ),
                ],
                option('rename', 'Rename $kind', Icons.edit_outlined),
                option(
                  'close',
                  'Close $kind',
                  Icons.close_rounded,
                  danger: true,
                ),
              ],
            ),
          ),
        );
      },
    );
    if (choice == null || !mounted || widget.layout.generation != generation) {
      return;
    }
    if (choice == 'read') {
      await review(id, label);
      return;
    }
    if (choice == 'tab') {
      await create('tab', id);
      return;
    }
    final request = <String, Object>{'action': '$kind.$choice', 'target': id};
    if (choice == 'right' || choice == 'down') {
      request['action'] = 'pane.split';
      request['direction'] = choice;
    }
    if (choice == 'rename') {
      final name = await prompt('Rename $kind', label);
      if (name == null) return;
      request['label'] = name;
    } else if (choice == 'close') {
      final count = panes.length;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text('Close $kind \u201c$label\u201d?'),
          content: Text(
            'This closes $count ${count == 1 ? "pane" : "panes"} and can stop running commands.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: Text(
                'Close',
                style: TextStyle(color: context.colors.error),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      request['panes'] = panes;
    }
    await send(
      generation,
      request,
      dismiss: !['rename', 'close'].contains(choice),
    );
  }

  Future<void> create(String kind, [String? workspace]) async {
    if (!enabled || working) return;
    final generation = widget.layout.generation!;
    final name = await prompt('New $kind', '');
    if (name == null) return;
    await send(generation, {
      'action': '$kind.create',
      'label': name,
      'target': ?workspace,
    }, dismiss: true);
  }

  Future<void> send(
    String generation,
    Map<String, Object> request, {
    bool dismiss = false,
  }) async {
    if (!mounted || working || widget.layout.generation != generation) return;
    markBusy(true);
    try {
      final result = await widget.action!(generation, request);
      if (result['ok'] != true) throw const FormatException();
      if (!mounted) return;
      if (dismiss && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      } else {
        await widget.reload();
      }
    } catch (_) {
      if (mounted) {
        markBusy(
          false,
          'Could not confirm that change. Check the layout before trying again.',
        );
        await widget.reload();
      }
      return;
    }
    if (mounted) markBusy(false);
  }

  Future<void> review(String pane, String label) async {
    if (working || !enabled) return;
    final act = widget.action!;
    final generation = widget.layout.generation!;
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      requestFocus: false,
      backgroundColor: context.colors.base,
      builder: (_) => _PaneReader(
        label: label,
        pane: pane,
        read: (lines) => act(generation, {
          'action': 'pane.read',
          'target': pane,
          'lines': lines,
        }),
      ),
    );
  }
}
