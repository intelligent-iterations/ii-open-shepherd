part of 'shell_test.dart';

void recoveryTests() {
  if (const bool.fromEnvironment('SSH_LONG_IDLE_QA')) {
    testWidgets(
      'Herdr survives an eleven-minute idle interval and restores its pane after a long background outage',
      (t) async {
        final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
        final sockets = <Socket>[];
        final replies = <StreamSubscription<List<int>>>[];
        proxy.listen((phone) async {
          final host = await Socket.connect(endpoint.host, endpoint.port);
          sockets.addAll([host, phone]);
          phone.listen(
            host.add,
            onDone: host.destroy,
            onError: (Object _) => host.destroy(),
          );
          replies.add(
            host.listen(
              phone.add,
              onDone: phone.destroy,
              onError: (Object _) => phone.destroy(),
            ),
          );
          unawaited(host.done.catchError((Object _) {}));
          unawaited(phone.done.catchError((Object _) {}));
        });
        addTearDown(() async {
          await proxy.close();
          for (final r in replies) {
            await r.cancel();
          }
          for (final s in sockets) {
            s.destroy();
          }
        });
        final address = Endpoint('127.0.0.1', proxy.port, endpoint.user);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(address.pinKey, pin);
        Widget screen() => MaterialApp(
          home: ShellPage(
            herdr: true,
            endpoint: address,
            secret: password,
            keyText: null,
            prefs: prefs,
          ),
        );
        Terminal current() =>
            t.widget<TerminalView>(find.byType(TerminalView)).terminal;
        final tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
        final name = 'idle-$tag';
        await t.pumpWidget(screen());
        await launchHerdrFromShell(t, command: 'herdr --session $name');
        await until(
          t,
          () =>
              prefs.getStringList(address.resumeKey)?.last == name &&
              current().buffer.getText().contains(r'relaysim$'),
          'named session checkpoint saved',
        );
        current().textInput(
          " export RELAY_QA=$tag; "
          r"""printf 'BEFORE-%s\n' "$RELAY_QA" """,
        );
        current().keyInput(TerminalKey.enter);
        await until(
          t,
          () => current().buffer.getText().contains('BEFORE-$tag'),
          'remote shell marker established',
        );
        await Future<void>.delayed(const Duration(minutes: 11));
        expect(replies, hasLength(1));
        current().textInput(r""" printf 'IDLE-%s\n' "$RELAY_QA" """);
        current().keyInput(TerminalKey.enter);
        await until(
          t,
          () => current().buffer.getText().contains('IDLE-$tag'),
          'same SSH transport and shell after eleven minutes idle',
        );

        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        replies.single.pause();
        await Future<void>.delayed(const Duration(minutes: 11));
        expect(replies, hasLength(1));
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await until(
          t,
          () =>
              replies.length == 2 &&
              find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty &&
              current().isUsingAltBuffer,
          'reattached after background outage',
          timeout: const Duration(seconds: 35),
        );
        current().textInput(r""" printf 'WAKE-%s\n' "$RELAY_QA" """);
        current().keyInput(TerminalKey.enter);
        await until(
          t,
          () => current().buffer.getText().contains('WAKE-$tag'),
          'recovered shell still has its environment',
        );
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
        await prefs.reload();
        expect(prefs.getStringList(address.resumeKey)?.last, name);
        await t.pumpWidget(screen());
        await until(
          t,
          () =>
              find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty &&
              current().isUsingAltBuffer,
          'fresh screen restores the verified account and pane',
        );
        current().textInput(r""" printf 'COLD-%s\n' "$RELAY_QA" """);
        current().keyInput(TerminalKey.enter);
        await until(
          t,
          () => current().buffer.getText().contains('COLD-$tag'),
          'restored process accepts input',
        );
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
      },
      timeout: const Timeout(Duration(minutes: 26)),
    );
  }

  testWidgets(
    'Herdr tolerates delayed SSH replies and recovers from a silent link',
    (t) async {
      final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      final replies = <StreamSubscription<List<int>>>[];
      var interruptNextLogin = false;
      var interruptedLogins = 0;
      proxy.listen((phone) async {
        if (interruptNextLogin) {
          interruptNextLogin = false;
          interruptedLogins++;
          phone.destroy();
          return;
        }
        final host = await Socket.connect(endpoint.host, endpoint.port);
        sockets.addAll([phone, host]);
        phone.listen(
          host.add,
          onDone: host.destroy,
          onError: (Object _) => host.destroy(),
        );
        replies.add(
          host.listen(
            phone.add,
            onDone: phone.destroy,
            onError: (Object _) => phone.destroy(),
          ),
        );
        unawaited(phone.done.catchError((Object _) {}));
        unawaited(host.done.catchError((Object _) {}));
      });
      addTearDown(() async {
        await proxy.close();
        for (final reply in replies) {
          await reply.cancel();
        }
        for (final socket in sockets) {
          socket.destroy();
        }
      });

      final address = Endpoint('127.0.0.1', proxy.port, endpoint.user);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(address.pinKey, pin);
      await t.pumpWidget(
        MaterialApp(
          home: ShellPage(
            herdr: true,
            endpoint: address,
            secret: password,
            keyText: null,
            prefs: prefs,
          ),
        ),
      );
      await launchHerdrFromShell(t);
      final term = t.widget<TerminalView>(find.byType(TerminalView)).terminal;
      await until(
        t,
        () =>
            term.isUsingAltBuffer &&
            term.buffer.getText().contains('relaysim\$'),
        'pane attached',
      );
      final tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
      replies.single.pause();
      // Resuming the app probes the existing transport immediately.
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      term.textInput(" printf 'M$tag-%s\\n' SURVIVED");
      term.keyInput(TerminalKey.enter);
      await Future<void>.delayed(const Duration(seconds: 12));
      await t.pump();
      expect(replies, hasLength(1));
      expect(find.byTooltip('Browse Herdr tabs'), findsOneWidget);
      expect(term.buffer.getText(), isNot(contains('M$tag-SURVIVED')));
      replies.single.resume();
      await until(
        t,
        () => term.buffer.getText().contains('M$tag-SURVIVED'),
        'the same transport delivers the delayed output',
      );

      interruptNextLogin = true;
      replies.single.pause();
      await until(
        t,
        () =>
            replies.length == 2 &&
            find.byTooltip('Browse Herdr tabs').evaluate().isNotEmpty &&
            term.buffer.getText().contains('M$tag-SURVIVED'),
        'silent link replaced and pane history retained',
        timeout: const Duration(seconds: 130),
      );
      expect(interruptedLogins, 1);
      term.textInput(" printf 'M$tag-%s\\n' RECONNECTED");
      term.keyInput(TerminalKey.enter);
      await until(
        t,
        () => term.buffer.getText().contains('M$tag-RECONNECTED'),
        'reattached pane accepts input',
      );
      await t.pumpWidget(const SizedBox.shrink());
      await t.pumpAndSettle();
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
