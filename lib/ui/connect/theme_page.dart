import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';

class ThemePage extends StatefulWidget {
  const ThemePage({
    super.key,
    required this.preferences,
    required this.onChanged,
  });

  final SharedPreferences preferences;
  final ValueChanged<ShepherdTheme> onChanged;

  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage> {
  final _selectedRow = GlobalKey();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final row = _selectedRow.currentContext;
      if (row != null) {
        Scrollable.ensureVisible(row, alignment: 0.35);
      }
    });
  }

  Future<void> _select(ShepherdTheme theme) async {
    if (_saving || theme == context.colors.theme) return;
    _saving = true;
    widget.onChanged(theme);
    final messenger = ScaffoldMessenger.of(context);
    bool saved;
    try {
      saved = await widget.preferences.setString(
        ShepherdTheme.preferenceKey,
        theme.id,
      );
    } catch (_) {
      saved = false;
    } finally {
      _saving = false;
    }
    if (!saved && messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Theme applied for now. Could not save it on this device.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Theme')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: LayoutBuilder(builder: _content),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context, BoxConstraints size) {
    // Keep the sample in view except when that crowds out the choices.
    final compact =
        size.maxHeight < 420 || MediaQuery.textScalerOf(context).scale(16) > 24;
    return Column(
      children: [
        if (!compact) const _Preview(),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) const _Preview(),
                ..._group('Dark', Brightness.dark),
                ..._group('Light', Brightness.light),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _group(String label, Brightness mode) {
    final current = context.colors.theme;
    return [
      Semantics(
        header: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 16, 0, 6),
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: context.colors.subtle),
          ),
        ),
      ),
      for (final theme in ShepherdTheme.values)
        if (theme.brightness == mode)
          ListTile(
            key: theme == current ? _selectedRow : null,
            selected: theme == current,
            selectedTileColor: context.colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: _Swatch(theme),
            title: Text(theme.label),
            subtitle: theme == ShepherdTheme.terminal
                ? const Text('Original Open Shepherd colors')
                : null,
            trailing: theme == current
                ? Icon(Icons.check_rounded, color: context.colors.accent)
                : null,
            onTap: () => _select(theme),
          ),
    ];
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.theme);
  final ShepherdTheme theme;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
    decoration: BoxDecoration(
      color: theme.base,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: context.colors.highlightHigh),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (final color in [theme.accent, theme.cyan, theme.yellow, theme.red])
          DecoratedBox(
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: const SizedBox.square(dimension: 9),
          ),
      ],
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final terminal = colors.terminal;
    return Semantics(
      label: 'Terminal preview in ${colors.theme.label}',
      excludeSemantics: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: terminal.background,
          border: Border.all(color: colors.highlightMed),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text.rich(
          TextSpan(
            style: TextStyle(
              fontFamily: monoFamily,
              fontFamilyFallback: monoFallback,
              fontSize: 14,
              height: 1.5,
              color: terminal.foreground,
            ),
            children: [
              TextSpan(
                text: '~/app ',
                style: TextStyle(color: terminal.cyan),
              ),
              TextSpan(
                text: 'main\n',
                style: TextStyle(color: terminal.yellow),
              ),
              TextSpan(
                text: r'$ ',
                style: TextStyle(color: colors.accent),
              ),
              const TextSpan(text: 'flutter test\n'),
              TextSpan(
                text: 'All tests passed!',
                style: TextStyle(color: terminal.green),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
