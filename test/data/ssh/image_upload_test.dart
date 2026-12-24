import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/image_upload.dart';

/// Runs the upload exactly as an SSH login shell would, in a disposable home.
Future<({int code, String out})> upload(
  Directory home,
  List<int> bytes, {
  String type = 'png',
}) async {
  final process = await Process.start(
    '/bin/sh',
    ['-c', ImageUpload.command(type)],
    environment: {'HOME': home.path, 'PATH': '/usr/bin:/bin'},
    includeParentEnvironment: false,
  );
  final out = process.stdout.transform(utf8.decoder).join();
  process.stdin.add(bytes);
  await process.stdin.close();
  return (code: await process.exitCode, out: await out);
}

String mode(String path) {
  final stat = FileStat.statSync(path);
  return (stat.mode & 0x1ff).toRadixString(8);
}

void main() {
  late Directory home;
  setUp(() async {
    home = await Directory.systemTemp.createTemp('open-shepherd-image-test-');
  });
  tearDown(() async {
    if (home.path.contains('open-shepherd-image-test-')) {
      await home.delete(recursive: true);
    }
  });

  test('keeps the script free of quotes that would end the command', () {
    final command = ImageUpload.command('jpg');
    expect(command, startsWith("exec /bin/sh -c '"));
    expect(command.substring(17, command.length - 1), isNot(contains("'")));
    expect(command, contains('image.jpg'));
    expect(() => ImageUpload.command('svg'), throwsFormatException);
    expect(() => ImageUpload.command("png';reboot;'"), throwsFormatException);
  });

  test('saves the image where only its owner can read it', () async {
    final bytes = Uint8List.fromList(List.generate(70000, (i) => i % 251));
    final result = await upload(home, bytes);
    expect(result.code, 0);
    final path = ImageUpload.path(utf8.encode(result.out), 'png');
    expect(
      path,
      matches(
        RegExp(
          '^${RegExp.escape(home.path)}/\\.cache/open-shepherd/images/[^/]+/image\\.png\$',
        ),
      ),
    );
    expect(await File(path).readAsBytes(), bytes);
    expect(mode(path), '600');
    expect(mode(File(path).parent.path), '700');
  });

  test('rejects empty and oversized images without leaving a folder', () async {
    final root = Directory('${home.path}/.cache/open-shepherd/images');
    expect((await upload(home, const [])).code, 3);
    expect((await upload(home, Uint8List(ImageUpload.maxBytes + 1))).code, 3);
    expect(await root.list().toList(), isEmpty);
  });

  test('removes uploads older than a day and keeps recent ones', () async {
    final first = await upload(home, const [1, 2, 3]);
    final kept = File(first.out.trim()).parent;
    final old = await Directory(
      '${kept.parent.path}/stale',
    ).create(recursive: true);
    await File('${old.path}/image.png').writeAsBytes(const [4]);
    final touched = await Process.run('touch', [
      '-t',
      '202001010000',
      old.path,
    ]);
    expect(touched.exitCode, 0);
    final second = await upload(home, const [5, 6]);
    expect(second.code, 0);
    expect(await old.exists(), isFalse);
    expect(await kept.exists(), isTrue);
    expect(await File(second.out.trim()).exists(), isTrue);
  });

  test('accepts only an absolute path to the requested image type', () {
    List<int> out(String text) => utf8.encode(text);
    expect(ImageUpload.path(out('/h/a/image.gif\n'), 'gif'), '/h/a/image.gif');
    for (final text in [
      'h/a/image.gif',
      '/h/a/image.png',
      '/h/\u001b[2J/image.gif',
      '/h/a\n/image.gif',
    ]) {
      expect(() => ImageUpload.path(out(text), 'gif'), throwsFormatException);
    }
    expect(
      () => ImageUpload.path(List.filled(4097, 47), 'gif'),
      throwsFormatException,
    );
  });

  test('escapes the pasted path like a dropped file', () {
    expect(
      ImageUpload.pasteText(
        '/srv/dev/.cache/open-shepherd/images/a1/image.png',
      ),
      '/srv/dev/.cache/open-shepherd/images/a1/image.png',
    );
    expect(
      ImageUpload.pasteText("/srv/Jo Doe/it's/image.png"),
      "/srv/Jo\\ Doe/it\\'s/image.png",
    );
  });
}
