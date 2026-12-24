part of 'shell_page.dart';

Color _phaseColor(BuildContext context, _Phase phase) => switch (phase) {
  _Phase.connecting => context.colors.warning,
  _Phase.live => context.colors.live,
  _Phase.ended => context.colors.subtle,
  _Phase.failed => context.colors.error,
};

class _SessionTitle extends StatelessWidget {
  const _SessionTitle({
    required this.name,
    required this.phase,
    required this.status,
    required this.compact,
  });
  final String name;
  final _Phase phase;
  final String status;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = _phaseColor(context, phase);
    final label = switch (phase) {
      _Phase.connecting => status,
      _Phase.live => 'Connected',
      _Phase.ended => status,
      _Phase.failed => 'Connection failed',
    };
    final dot = AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: phase == _Phase.live
            ? [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 6)]
            : null,
      ),
    );
    final title = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: monoFamily,
        fontFamilyFallback: monoFallback,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: context.colors.text,
      ),
    );
    // VoiceOver announces every status change, including full error text.
    final statusLine = Semantics(
      liveRegion: true,
      label: status,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          dot,
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: phase == _Phase.failed ? color : context.colors.subtle,
              ),
            ),
          ),
        ],
      ),
    );

    // Landscape phones: one line to leave room for the terminal.
    if (compact) {
      return Row(
        children: [
          Flexible(flex: 3, child: title),
          const SizedBox(width: 14),
          Flexible(flex: 2, child: statusLine),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [title, const SizedBox(height: 3), statusLine],
    );
  }
}

/// Covers the empty terminal until the shell opens.
class _PreSessionView extends StatelessWidget {
  const _PreSessionView({
    required this.phase,
    required this.status,
    required this.address,
    required this.hostKeyIssue,
    required this.onBack,
  });
  final _Phase phase;
  final String status;
  final String address;
  final bool hostKeyIssue;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final connecting = phase == _Phase.connecting;
    return ColoredBox(
      color: context.colors.base,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (connecting)
                  SizedBox.square(
                    dimension: 30,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: context.colors.accent,
                    ),
                  )
                else
                  ExcludeSemantics(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: context.colors.error.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        hostKeyIssue
                            ? Icons.gpp_maybe_outlined
                            : Icons.link_off_rounded,
                        color: context.colors.error,
                        size: 28,
                      ),
                    ),
                  ),
                const SizedBox(height: 18),
                Text(
                  connecting ? 'Connecting\u2026' : status,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: connecting ? 17 : 16,
                    fontWeight: connecting ? FontWeight.w600 : FontWeight.w500,
                    height: 1.4,
                    color: context.colors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  address,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: monoFamily,
                    fontFamilyFallback: monoFallback,
                    fontSize: 13,
                    color: context.colors.subtle,
                  ),
                ),
                if (!connecting) ...[
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: onBack,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 50),
                    ),
                    child: const Text('Back'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown in place of the key bar after a session ends, keeping the output.
class _EndedBar extends StatelessWidget {
  const _EndedBar({
    required this.status,
    required this.failed,
    required this.onBack,
    required this.onReconnect,
  });
  final String status;
  final bool failed;
  final VoidCallback onBack;
  final VoidCallback? onReconnect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
        border: Border(top: BorderSide(color: context.colors.highlightMed)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        child: Row(
          children: [
            Icon(
              failed ? Icons.error_outline_rounded : Icons.link_off_rounded,
              size: 20,
              color: failed ? context.colors.error : context.colors.subtle,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                status,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  color: context.colors.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(onPressed: onReconnect, child: const Text('Reconnect')),
            TextButton(onPressed: onBack, child: const Text('Back')),
          ],
        ),
      ),
    );
  }
}
