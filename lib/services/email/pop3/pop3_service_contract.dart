import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// POP3 receiving contract prepared for future POP3 account support.
///
/// IMAP is the primary receiving protocol in Phase 2; POP3 adapters can
/// implement this interface without changing domain or UI layers.
abstract interface class Pop3ServiceContract {
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  });

  Future<List<EmailMessage>> fetchMessages({
    required EmailAccount account,
    required AccountCredentials credentials,
    int limit = 25,
  });
}
