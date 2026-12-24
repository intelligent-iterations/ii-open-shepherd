part of 'shell_page.dart';

extension _HostVerification on _ShellPageState {
  Future<bool> verify(String type, Uint8List bytes) async {
    final fingerprint = utf8.decode(bytes);
    final stored = widget.prefs.getString(widget.endpoint.pinKey);
    if (widget.requiredPin != null &&
        (widget.requiredPin != fingerprint || widget.requiredPin != stored)) {
      trustError = 'Host key changed. Saved login blocked.';
      return false;
    }
    if (stored != null) {
      if (stored == fingerprint) {
        verifiedPin = fingerprint;
        return true;
      }
      trustError =
          'Host key changed. Verify the new fingerprint with the server administrator before updating the saved key.';
      return false;
    }
    if (!mounted) return false;
    final ok = await _confirmHost(context, widget.endpoint, type, fingerprint);
    if (!mounted || ok != true) {
      trustError = 'Host trust was declined.';
      return false;
    }
    if (!await widget.prefs.setString(widget.endpoint.pinKey, fingerprint)) {
      // SharedPreferences changes its in-memory cache before the disk write.
      await widget.prefs.remove(widget.endpoint.pinKey);
      trustError = 'Could not save the host fingerprint.';
      return false;
    }
    verifiedPin = fingerprint;
    return mounted;
  }
}

Future<bool?> _confirmHost(
  BuildContext context,
  Endpoint endpoint,
  String type,
  String fingerprint,
) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => AlertDialog(
    icon: Icon(Icons.shield_outlined, color: context.colors.warning, size: 30),
    title: const Text('Trust this host?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Compare this fingerprint with the one on ${endpoint.address}.'),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.colors.base,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: context.colors.highlightMed),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  type,
                  style: TextStyle(
                    color: context.colors.warning,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                SelectableText(
                  fingerprint,
                  style: TextStyle(
                    fontFamily: monoFamily,
                    fontFamilyFallback: monoFallback,
                    fontSize: 13,
                    height: 1.45,
                    color: context.colors.text,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialogContext, false),
        style: TextButton.styleFrom(foregroundColor: context.colors.subtle),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(dialogContext, true),
        style: FilledButton.styleFrom(minimumSize: const Size(96, 46)),
        child: const Text('Trust host'),
      ),
    ],
  ),
);
