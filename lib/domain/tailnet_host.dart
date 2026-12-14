import 'dart:convert';
import 'dart:io';

const directoryKey = 'tailnet.sshHosts';

class TailnetHost {
  const TailnetHost(this.name, this.address);
  final String name, address;

  static List<TailnetHost> decode(String data) {
    final result = <TailnetHost>[];
    Object? decoded;
    try {
      decoded = jsonDecode(data);
    } on FormatException {
      return result;
    }
    if (decoded is! List) return result;
    for (final item in decoded.take(24)) {
      if (item case {'name': String name, 'host': String host, 'port': 22}) {
        final bytes = InternetAddress.tryParse(host)?.rawAddress;
        if (bytes != null &&
            bytes.length == 4 &&
            bytes[0] == 100 &&
            bytes[1] >= 64 &&
            bytes[1] <= 127 &&
            name.length <= 255 &&
            name.isNotEmpty) {
          result.add(TailnetHost(name, host));
        }
      }
    }
    return result;
  }
}
