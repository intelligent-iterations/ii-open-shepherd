part of 'shell_page.dart';

extension _ShellLinks on _ShellPageState {
  void linkChanged() {
    linkDeadline?.cancel();
    offeredTarget = null;
    if (NotificationLinks.pending.value != null) unawaited(openPendingLink());
  }

  void offerSignIn(HerdrTarget target) {
    if (identical(offeredTarget, target)) return;
    offeredTarget = target;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Sign in to ${target.endpoint.user}@${target.endpoint.host} to open Herdr · ${target.session}.',
        ),
        action: SnackBarAction(
          label: 'Switch',
          onPressed: () {
            if (!mounted ||
                !identical(NotificationLinks.pending.value, target)) {
              return;
            }
            dismissSheets();
            back();
          },
        ),
      ),
    );
  }

  void dismissSheets() {
    final shellRoute = ModalRoute.of(context);
    if (shellRoute != null && shellRoute.isActive) {
      Navigator.of(
        context,
      ).popUntil((route) => route == shellRoute || route is! PopupRoute);
    }
  }

  Future<void> openPendingLink() async {
    final target = NotificationLinks.pending.value;
    if (!mounted || closing || !foreground || openingTarget || target == null) {
      return;
    }
    final sameAccount =
        herdrEnabled && target.matches(widget.endpoint, widget.prefs);
    final session = herdrSession;
    if (!sameAccount || (session != null && session != target.session)) {
      offerSignIn(target);
      return;
    }
    final active = connection;
    if (!live || active == null) return; // retry when the SSH transport returns
    if (session == null) {
      if (savedSession != target.session || !active.supportsHerdr) {
        offerSignIn(target);
      } else {
        linkDeadline ??= Timer(const Duration(seconds: 12), () {
          if (mounted &&
              live &&
              herdrSession == null &&
              identical(target, NotificationLinks.pending.value)) {
            NotificationLinks.clear(target);
            linkMessage('This Herdr session is no longer available.');
          }
        });
      }
      return;
    }

    linkDeadline?.cancel();
    openingTarget = true;
    bool current() =>
        mounted &&
        !closing &&
        identical(active, connection) &&
        session == herdrSession &&
        identical(target, NotificationLinks.pending.value);
    try {
      final tab = await active.focusCompletion(
        terminalId,
        session,
        target.generation,
        target.pane,
      );
      if (!current()) return;
      resetKeyboard();
      dismissSheets();
      NotificationLinks.clear(target);
      viewportKey.currentState?.revealFocused();
      final layout = await navigationKey.currentState?.refresh();
      if (mounted &&
          identical(active, connection) &&
          layout != null &&
          layout.active != tab) {
        linkMessage('Herdr changed tabs while opening the notification.');
      }
    } on Object catch (error) {
      if (!current()) return;
      if (isTransportFailure(error)) {
        // Keep the target for the authenticated replacement connection.
        active.close();
      } else {
        NotificationLinks.clear(target);
        linkMessage('That Herdr session or pane is no longer available.');
      }
    } finally {
      openingTarget = false;
      if (mounted &&
          (!identical(target, NotificationLinks.pending.value) ||
              !identical(active, connection))) {
        unawaited(openPendingLink());
      }
    }
  }

  void linkMessage(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}
