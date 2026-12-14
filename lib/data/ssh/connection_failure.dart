import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

class ConnectionFailure implements Exception {
  const ConnectionFailure(this.message);
  final String message;
}

String explainFailure(Object error) {
  if (error is ConnectionFailure) return error.message;
  if (isTransportFailure(error)) {
    return 'Could not reach the host. Check the address, port, and Wi-Fi or VPN connection.';
  }
  if (error is SSHAuthError) {
    return 'Sign-in failed. Check your username and credentials.';
  }
  return 'The SSH session could not be established. Check that the server accepts interactive SSH.';
}

bool isTransportFailure(Object error) {
  if (error is SSHAuthAbortError) {
    final cause = error.reason;
    return cause == null || isTransportFailure(cause);
  }
  if (error is SSHStateError) {
    return const {
      'SSH client closed',
      'SSH connection closed',
      'Transport is closed',
      'Transport closed before the key exchange completed',
      'Channel closed before receiving request reply',
    }.contains(error.message);
  }
  return error is SocketException ||
      error is TimeoutException ||
      error is SSHSocketError ||
      error is SSHDisconnectError ||
      (error is SSHHandshakeError && error.message == 'Handshake timed out');
}
