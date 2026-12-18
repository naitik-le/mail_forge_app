import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

/// Validates email composition fields and prevents CRLF header injection.
abstract final class EmailComposeValidator {
  static final RegExp _headerInjectionRegex = RegExp(r'[\r\n\x00-\x1F\x7F]');

  /// Returns `true` if [value] contains CR, LF, or control characters that
  /// could be used for SMTP/MIME header injection.
  static bool containsHeaderInjection(String value) {
    return _headerInjectionRegex.hasMatch(value);
  }

  /// Strips CR/LF/control characters for safe single-line header values.
  static String sanitizeHeaderText(String value) {
    return value.replaceAll(_headerInjectionRegex, ' ').trim();
  }

  /// Parses and validates a single recipient string (e.g. `"Alice <alice@example.com>"`
  /// or `"alice@example.com"`). Throws [ValidationFailure] if invalid.
  static EmailRecipient parseAndValidateRecipient(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) {
      throw const ValidationFailure(
        message: 'Recipient email address is empty.',
      );
    }
    if (containsHeaderInjection(trimmed)) {
      throw const ValidationFailure(
        message: 'Recipient contains invalid control or newline characters.',
      );
    }

    final angleMatch = RegExp(r'^(.+?)\s*<([^<>]+)>$').firstMatch(trimmed);
    if (angleMatch != null) {
      final name = angleMatch.group(1)?.trim().replaceAll('"', '');
      final email = ConnectionValidator.validateEmailAddress(
        angleMatch.group(2) ?? '',
      );
      return EmailRecipient(
        emailAddress: email,
        displayName: (name != null && name.isNotEmpty) ? name : null,
      );
    }

    final email = ConnectionValidator.validateEmailAddress(trimmed);
    return EmailRecipient(emailAddress: email);
  }

  /// Deduplicates recipients case-insensitively by email address while
  /// preserving insertion order.
  static List<EmailRecipient> deduplicateRecipients(
    Iterable<EmailRecipient> recipients,
  ) {
    final seen = <String>{};
    final result = <EmailRecipient>[];
    for (final r in recipients) {
      final normalized = r.emailAddress.trim().toLowerCase();
      if (seen.add(normalized)) {
        result.add(r.copyWith(emailAddress: r.emailAddress.trim()));
      }
    }
    return List<EmailRecipient>.unmodifiable(result);
  }

  /// Validates a draft before sending via SMTP.
  static void validateDraftForSend(EmailDraft draft) {
    final allRecipients = <EmailRecipient>[
      ...draft.to,
      ...draft.cc,
      ...draft.bcc,
    ];
    if (allRecipients.isEmpty) {
      throw const ValidationFailure(
        message: 'Add at least one recipient in To, CC, or BCC.',
      );
    }

    for (final recipient in allRecipients) {
      if (containsHeaderInjection(recipient.emailAddress) ||
          (recipient.displayName != null &&
              containsHeaderInjection(recipient.displayName!))) {
        throw const ValidationFailure(
          message: 'Recipient contains invalid header characters.',
        );
      }
      ConnectionValidator.validateEmailAddress(recipient.emailAddress);
    }

    if (containsHeaderInjection(draft.subject)) {
      throw const ValidationFailure(
        message: 'Subject cannot contain line breaks or control characters.',
      );
    }

    final hasQuotedOriginal =
        draft.reference != null && draft.includeQuotedMessage;
    final hasBody =
        draft.plainTextBody.trim().isNotEmpty ||
        (draft.htmlBody != null && draft.htmlBody!.trim().isNotEmpty) ||
        hasQuotedOriginal;
    if (draft.subject.trim().isEmpty && !hasBody && draft.attachments.isEmpty) {
      throw const ValidationFailure(
        message: 'Add a subject, message body, or attachment before sending.',
      );
    }
  }
}
