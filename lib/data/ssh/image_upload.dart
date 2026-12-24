import 'dart:convert';

/// A pasted image goes into a private folder on the SSH host. The app then
/// pastes the file's path into the focused pane, where an agent such as Codex
/// or Claude Code attaches the image it names.
abstract final class ImageUpload {
  static const maxBytes = 20 * 1024 * 1024;
  static const maxImages = 4;
  static const types = {'png', 'jpg', 'gif', 'webp'};

  /// Folders older than a day are removed before each new upload. The script
  /// contains no single quote, so any login shell passes it to /bin/sh intact.
  static String command(String type) {
    if (!types.contains(type)) throw const FormatException('Unsupported image');
    return "exec /bin/sh -c '${_script.replaceAll('TYPE', type)}'";
  }

  static const _script =
      '''
umask 077
root="\${XDG_CACHE_HOME:-\$HOME/.cache}/open-shepherd/images"
mkdir -p "\$root" || exit 1
find "\$root" -mindepth 1 -maxdepth 1 -type d -mmin +1440 -exec rm -rf {} + 2>/dev/null
dir=\$(mktemp -d "\$root/XXXXXXXXXX") || exit 1
file="\$dir/image.TYPE"
head -c ${maxBytes + 1} >"\$file" || exit 1
size=\$(wc -c <"\$file")
if [ "\$size" -lt 1 ] || [ "\$size" -gt $maxBytes ]; then rm -rf "\$dir"; exit 3; fi
printf "%s\\n" "\$file"
''';

  /// Returns the saved file's absolute path from the command's output.
  static String path(List<int> output, String type) {
    if (output.length > 4096) throw const FormatException();
    final text = utf8.decode(output).trim();
    if (!text.startsWith('/') ||
        !text.endsWith('/image.$type') ||
        text.contains(RegExp(r'[\x00-\x1f\x7f]'))) {
      throw const FormatException('Invalid image path');
    }
    return text;
  }

  /// Escapes the path the way a terminal escapes a dropped file.
  static String pasteText(String path) => path.replaceAllMapped(
    RegExp(r'[^A-Za-z0-9/._~@%+=:,-]'),
    (m) => '\\${m[0]}',
  );
}
