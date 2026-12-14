import 'dart:convert';

class Endpoint {
  const Endpoint(this.host, this.port, this.user);
  final String host;
  final int port;
  final String user;
  String get address => host.contains(':') ? '[$host]:$port' : '$host:$port';
  String get pinKey => 'host-key.${address.toLowerCase()}';
  String get pluginKey =>
      'plugin.herdr.${jsonEncode([host.toLowerCase(), port, user])}';
  String get autoHerdrKey => 'auto.$pluginKey';
  String get resumeKey =>
      'herdr.resume.${jsonEncode([host.toLowerCase(), port, user])}';
}
