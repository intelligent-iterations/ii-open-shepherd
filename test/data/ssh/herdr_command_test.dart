import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/shell_connection.dart';

void main() {
  test('the SSH command carries the exact Herdr source', () async {
    final source = await File('host/relay_herdr.py').readAsBytes();
    final command = ShellConnection.herdrCommand();
    final payload = RegExp(r'b64decode\("([^"]+)"\)').firstMatch(command);
    expect(payload, isNotNull);
    expect(zlib.decode(base64Decode(payload!.group(1)!)), source);
  });
}
