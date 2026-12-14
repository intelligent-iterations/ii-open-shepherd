import 'dart:convert';

enum AlertMode {
  off,
  basic,
  preview;

  AlertMode forSession(String? saved, {required bool supportsReplies}) {
    final selected = AlertMode.values.asNameMap()[saved] ?? this;
    return selected == preview && !supportsReplies ? off : selected;
  }

  String? notificationBody(CompletionFrame frame, String pane) {
    final sequence = frame.panes[pane];
    if (sequence == null || this == off) return null;
    // Only an explicit privacy choice permits a counter without a reply.
    if (this == basic) return 'Pane $pane · Turn $sequence';
    final reply = frame.messages[pane];
    return reply == null || reply.trim().isEmpty ? null : reply;
  }
}

/// Bundled plugins supply a verified source identity and a stream of snapshots.
/// A new generation establishes a baseline instead of replaying old work.
abstract interface class TerminalAlertSource {
  String get identity;
  String get label;
  Object get transport;
  String? get previewDescription;
  Stream<CompletionFrame> watch(AlertMode mode, CompletionFrame? previous);
}

class CompletionFrame {
  const CompletionFrame(this.generation, this.panes, this.keys, this.messages);
  final String generation;
  final Map<String, int> panes;
  final Map<String, String> keys;
  final Map<String, String> messages;

  String get cursor =>
      jsonEncode({'generation': generation, 'panes': panes, 'keys': keys});

  factory CompletionFrame.decode(String line) {
    final data = jsonDecode(line);
    if (data is! Map ||
        data['generation'] is! String ||
        (data['generation'] as String).isEmpty ||
        (data['generation'] as String).length > 100) {
      throw const FormatException('Invalid generation');
    }
    final counts = Map<String, int>.from(data['panes'] as Map);
    final keys = Map<String, String>.from(data['keys'] as Map);
    final messages = Map<String, String>.from(data['messages'] as Map? ?? {});
    if (counts.length > 256 ||
        counts.values.any((n) => n < 0) ||
        counts.keys.any(
          (k) => !RegExp(r'^[a-zA-Z0-9._:-]+$').hasMatch(k) || k.length > 64,
        ) ||
        keys.keys.any((k) => !counts.containsKey(k)) ||
        keys.values.any((v) => !RegExp(r'^[0-9a-f]{64}$').hasMatch(v)) ||
        messages.keys.any((k) => !counts.containsKey(k)) ||
        messages.values.any((v) => v.length > 1000)) {
      throw const FormatException('Invalid completion data');
    }
    return CompletionFrame(data['generation'], counts, keys, messages);
  }

  Iterable<String> advancedSince(CompletionFrame? last) sync* {
    if (last == null || generation != last.generation) return;
    for (final entry in panes.entries) {
      if (entry.value > (last.panes[entry.key] ?? 0)) yield entry.key;
    }
  }
}
