import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';

void main() {
  group('ErrorMessageMapper', () {
    test('returns EmailFailure message directly', () {
      const failure = ConnectionFailure(
        message: 'Unable to reach IMAP server.',
      );
      expect(
        ErrorMessageMapper.toUserMessage(failure),
        'Unable to reach IMAP server.',
      );
    });

    test('maps MissingPluginException to user-friendly restart message', () {
      final error = MissingPluginException(
        'No implementation found for method getDatabasesPath on channel com.tekartik.sqflite',
      );
      final msg = ErrorMessageMapper.toUserMessage(error);
      expect(msg, isNot(contains('MissingPluginException')));
      expect(msg, isNot(contains('com.tekartik.sqflite')));
      expect(msg, contains('restart the app'));
    });

    test(
      'maps TimeoutException and unknown errors without leaking raw strings',
      () {
        expect(
          ErrorMessageMapper.toUserMessage(TimeoutException('raw timeout')),
          contains('timed out'),
        );
        expect(
          ErrorMessageMapper.toUserMessage(Exception('secret internal trace')),
          'Something went wrong. Please try again.',
        );
      },
    );
  });
}
