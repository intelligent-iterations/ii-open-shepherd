import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/session_catalog.dart';
import 'package:ii_open_shepherd/ui/terminal/session_picker.dart';

void main() {
  test('only running names can enter the picker', () {
    final sessions = SessionCatalog.running(
      utf8.encode(
        jsonEncode({
          'sessions': [
            for (final name in [
              'api',
              'default',
              'api',
              'tools.1',
              '-v',
              '../x',
              'bad name',
              'bad\nname',
              'x;echo test',
              '',
            ])
              {'name': name, 'running': true},
            {'name': 'old', 'running': false},
            {'name': 'invalid', 'running': 'true'},
          ],
        }),
      ),
    );
    expect(sessions, ['api', 'default', 'tools.1']);
    expect(
      () => SessionCatalog.running(List.filled(262145, 0)),
      throwsFormatException,
    );
    expect(
      () => SessionCatalog.running(utf8.encode('{}')),
      throwsFormatException,
    );
  });
  test('ordinary attach uses the TUI binary and no helper', () {
    expect(
      SessionCatalog.launch('example'),
      contains('session attach "example"'),
    );
    expect(SessionCatalog.launch('default'), isNot(contains('session attach')));
    for (final cmd in [SessionCatalog.list, SessionCatalog.launch('example')]) {
      expect(cmd, isNot(contains('python')));
      expect(cmd, isNot(contains('HERDR_CONFIG_PATH')));
    }
    for (final name in ['-v', '.', 'x\n', 'one;two', r'$(id)', 'a"b']) {
      expect(() => SessionCatalog.launch(name), throwsFormatException);
    }
  });
  testWidgets('the last session is first and no session opens without a tap', (
    t,
  ) async {
    String? picked;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await chooseSession(c, 'host', [
                  'api',
                  'docs',
                ], 'docs');
              },
              child: const Text('pick'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('pick'));
    await t.pumpAndSettle();
    expect(picked, isNull);
    expect(
      t.getTopLeft(find.text('docs')).dy,
      lessThan(t.getTopLeft(find.text('api')).dy),
    );
    await t.tap(find.text('api'));
    await t.pumpAndSettle();
    expect(picked, 'api');
  });
  testWidgets('find a running session beyond the initial viewport', (t) async {
    String? picked;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                picked = await chooseSession(
                  context,
                  'host',
                  List.generate(65, (i) => 'Studio-$i'),
                  'Studio-5',
                );
              },
              child: const Text('pick'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('pick'));
    await t.pumpAndSettle();
    final filter = find.widgetWithText(TextField, 'Find a session');
    await t.enterText(filter, 'no matches');
    await t.pumpAndSettle();
    expect(find.text('No running sessions match.'), findsOneWidget);
    expect(find.text('Start default session'), findsNothing);
    await t.enterText(filter, '  sTudio-64 ');
    await t.pumpAndSettle();
    expect(picked, isNull);
    expect(find.text('Studio-5'), findsNothing);
    await t.tap(find.text('Studio-64'));
    await t.pumpAndSettle();
    expect(picked, 'Studio-64');
  });
}
