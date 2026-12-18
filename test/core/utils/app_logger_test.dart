import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/core/utils/app_logger.dart';

void main() {
  group('AppLogger.sanitize', () {
    test('redacts Bearer and Basic authorization tokens', () {
      expect(
        AppLogger.sanitize('Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.abc'),
        'Authorization: Bearer [REDACTED]',
      );
      expect(
        AppLogger.sanitize('Header Basic dXNlcjpwYXNz'),
        'Header Basic [REDACTED]',
      );
    });

    test('redacts password and token key-value pairs', () {
      expect(
        AppLogger.sanitize('password=mySecret123, access_token: tok_xyz'),
        'password=[REDACTED], access_token:[REDACTED]',
      );
    });

    test('leaves safe diagnostic messages unchanged', () {
      const msg = 'Connected to imap.example.com:993 (sslTls)';
      expect(AppLogger.sanitize(msg), msg);
    });
  });
}
