import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';

void main() {
  group('EmailFailure subtypes', () {
    test('exposes default codes, retryable flags, and formatted toString', () {
      const validation = ValidationFailure(message: 'Invalid port');
      const connection = ConnectionFailure(message: 'Timed out');
      const auth = AuthenticationFailure(
        message: 'App password required',
        requiresOAuth2: true,
        mayRequireAppPassword: true,
      );
      const downgrade = SecurityDowngradeFailure(message: 'TLS required');
      const discovery = DiscoveryFailure(message: 'DNS missing');
      const storage = StorageFailure(message: 'SQLite failed');
      const protocol = ProtocolFailure(message: 'BAD command');

      expect(validation.code, 'validation_error');
      expect(validation.isRetryable, isFalse);
      expect(
        validation.toString(),
        'ValidationFailure(validation_error): Invalid port',
      );

      expect(connection.code, 'connection_error');
      expect(connection.isRetryable, isTrue);

      expect(auth.code, 'auth_error');
      expect(auth.requiresOAuth2, isTrue);
      expect(auth.mayRequireAppPassword, isTrue);
      expect(auth.isRetryable, isFalse);

      expect(downgrade.code, 'security_downgrade_blocked');
      expect(downgrade.isRetryable, isFalse);

      expect(discovery.code, 'discovery_failed');
      expect(discovery.isRetryable, isTrue);

      expect(storage.code, 'storage_error');
      expect(storage.isRetryable, isFalse);

      expect(protocol.code, 'protocol_error');
      expect(protocol.isRetryable, isFalse);

      const customNoCode = ValidationFailure(
        message: 'Custom message',
        code: null,
      );
      expect(customNoCode.toString(), 'ValidationFailure: Custom message');
    });
  });
}
