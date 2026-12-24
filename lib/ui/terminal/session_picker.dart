import 'package:flutter/material.dart';

import '../core/theme.dart';

Future<String?> chooseSession(
  BuildContext context,
  String host,
  List<String> names,
  String? last,
) {
  final sessions = [
    if (last != null && names.contains(last)) last,
    ...names.where((name) => name != last),
  ];
  var query = '';
  return showModalBottomSheet<String>(
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final matches = sessions.where(
          (name) => name.toLowerCase().contains(query),
        );
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        return Padding(
          padding: EdgeInsets.only(bottom: keyboard),
          child: SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .75,
              ),
              child: ListView(
                shrinkWrap: true,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
                children: [
                  Text(
                    'Herdr sessions',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    host,
                    style: TextStyle(
                      color: context.colors.live,
                      fontFamily: monoFamily,
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (sessions.length > 5)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: TextField(
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: const InputDecoration(
                          labelText: 'Find a session',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) => setState(() {
                          query = value.trim().toLowerCase();
                        }),
                      ),
                    ),
                  if (matches.isEmpty) const Text('No running sessions match.'),
                  for (final name in matches)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        tileColor: context.colors.overlay,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: Icon(
                          Icons.terminal_rounded,
                          color: context.colors.accent,
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(fontFamily: monoFamily),
                        ),
                        subtitle: Text(
                          name == last
                              ? 'Last used on this phone'
                              : 'Running on host',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.pop(context, name),
                      ),
                    ),
                  if (query.isEmpty && !names.contains('default'))
                    OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context, 'default'),
                      icon: const Icon(Icons.add),
                      label: const Text('Start default session'),
                    ),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
