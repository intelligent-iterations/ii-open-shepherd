import 'package:dartssh2/dartssh2.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ii_open_shepherd/data/ssh/connection_failure.dart';

void main() {
  test(
    'closed SSH transports retry but rejected credentials and protocol errors stop',
    () {
      expect(
        isTransportFailure(SSHStateError('SSH connection closed')),
        isTrue,
      );
      expect(
        isTransportFailure(
          SSHAuthAbortError('aborted', SSHStateError('SSH client closed')),
        ),
        isTrue,
      );
      expect(isTransportFailure(SSHAuthFailError('rejected')), isFalse);
      expect(
        isTransportFailure(SSHStateError('unexpected protocol state')),
        isFalse,
      );
    },
  );
}
