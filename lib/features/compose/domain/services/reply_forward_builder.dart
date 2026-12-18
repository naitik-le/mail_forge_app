import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/core/validation/email_compose_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

/// Builds pre-populated [EmailDraft] instances for New, Reply, Reply All, and Forward.
abstract final class ReplyForwardBuilder {
  static EmailDraft build({
    required EmailAccount account,
    required ComposeMode mode,
    EmailMessageReference? reference,
    String? draftId,
  }) {
    final now = DateTime.now().toUtc();
    final id = draftId ?? 'draft_${now.microsecondsSinceEpoch}';

    if (mode == ComposeMode.newMessage || reference == null) {
      return EmailDraft(
        id: id,
        accountId: account.id,
        mode: ComposeMode.newMessage,
        createdAt: now,
        updatedAt: now,
      );
    }

    final ownAddresses = <String>{
      account.emailAddress.trim().toLowerCase(),
      account.username.trim().toLowerCase(),
    };

    switch (mode) {
      case ComposeMode.newMessage:
        return EmailDraft(
          id: id,
          accountId: account.id,
          createdAt: now,
          updatedAt: now,
        );

      case ComposeMode.reply:
        final replyTargets = reference.originalReplyTo.isNotEmpty
            ? reference.originalReplyTo
            : <EmailRecipient>[
                if (reference.originalSender != null) reference.originalSender!,
              ];
        return EmailDraft(
          id: id,
          accountId: account.id,
          mode: ComposeMode.reply,
          to: EmailComposeValidator.deduplicateRecipients(replyTargets),
          subject: _prefixSubject(reference.originalSubject, 'Re:'),
          // Keep editable compose TextField empty; quoted mail is rendered separately.
          plainTextBody: '',
          reference: reference.copyWith(
            inReplyTo: reference.originalMessageId,
            references: _nextReferences(reference),
          ),
          createdAt: now,
          updatedAt: now,
        );

      case ComposeMode.replyAll:
        final primaryReplyTargets = reference.originalReplyTo.isNotEmpty
            ? reference.originalReplyTo
            : <EmailRecipient>[
                if (reference.originalSender != null) reference.originalSender!,
              ];
        final rawTo =
            <EmailRecipient>[
              ...primaryReplyTargets,
              ...reference.originalTo,
            ].where(
              (r) =>
                  !ownAddresses.contains(r.emailAddress.trim().toLowerCase()),
            );
        final to = EmailComposeValidator.deduplicateRecipients(rawTo);
        final toSet = to.map((r) => r.emailAddress.toLowerCase()).toSet();

        final rawCc = reference.originalCc.where((r) {
          final lower = r.emailAddress.trim().toLowerCase();
          return !ownAddresses.contains(lower) && !toSet.contains(lower);
        });
        final cc = EmailComposeValidator.deduplicateRecipients(rawCc);

        return EmailDraft(
          id: id,
          accountId: account.id,
          mode: ComposeMode.replyAll,
          to: to,
          cc: cc,
          subject: _prefixSubject(reference.originalSubject, 'Re:'),
          // Keep editable compose TextField empty; quoted mail is rendered separately.
          plainTextBody: '',
          reference: reference.copyWith(
            inReplyTo: reference.originalMessageId,
            references: _nextReferences(reference),
          ),
          createdAt: now,
          updatedAt: now,
        );

      case ComposeMode.forward:
        return EmailDraft(
          id: id,
          accountId: account.id,
          mode: ComposeMode.forward,
          subject: _prefixSubject(reference.originalSubject, 'Fwd:'),
          // Keep editable compose TextField empty; forwarded mail is rendered separately.
          plainTextBody: '',
          attachments: reference.originalAttachments,
          reference: reference.copyWith(
            inReplyTo: null,
            references: const <String>[],
          ),
          createdAt: now,
          updatedAt: now,
        );
    }
  }

  /// Combines the user's new reply/forward text with the formatted original
  /// message when [includeQuotedMessage] is true.
  static String composeOutgoingPlainText({
    required String userPlainText,
    required ComposeMode mode,
    EmailMessageReference? reference,
    bool includeQuotedMessage = true,
  }) {
    if (!includeQuotedMessage ||
        reference == null ||
        mode == ComposeMode.newMessage) {
      return userPlainText;
    }
    final appendix = mode == ComposeMode.forward
        ? _forwardedBody(reference)
        : _quotedReplyBlock(reference);
    if (appendix.trim().isEmpty) return userPlainText;
    if (userPlainText.trim().isEmpty) return appendix.trimLeft();
    return '$userPlainText\n\n$appendix';
  }

  /// Combines the user's HTML body with a structured quoted/forwarded block when
  /// [includeQuotedMessage] is true.
  static String composeOutgoingHtml({
    required String userHtml,
    required ComposeMode mode,
    EmailMessageReference? reference,
    bool includeQuotedMessage = true,
  }) {
    if (!includeQuotedMessage ||
        reference == null ||
        mode == ComposeMode.newMessage) {
      return userHtml;
    }
    final innerHtml =
        (reference.originalHtmlBody != null &&
                reference.originalHtmlBody!.trim().isNotEmpty)
            ? reference.originalHtmlBody!.trim()
            : _escapeHtml(_originalCleanPlainText(reference))
                .replaceAll('\n', '<br>');
    if (mode == ComposeMode.forward) {
      final senderLabel = _escapeHtml(
        reference.originalSender?.formattedLabel ?? 'Unknown',
      );
      final dateLabel = _escapeHtml(
        reference.originalSentAt?.toUtc().toIso8601String() ?? 'Unknown',
      );
      final subjectLabel = _escapeHtml(reference.originalSubject);
      final toLabel = _escapeHtml(
        reference.originalTo.map((r) => r.formattedLabel).join(', '),
      );
      return '$userHtml<div class="gmail_quote">'
          '<div>---------- Forwarded message ---------<br>'
          'From: $senderLabel<br>'
          'Date: $dateLabel<br>'
          'Subject: $subjectLabel<br>'
          '${toLabel.isNotEmpty ? 'To: $toLabel<br>' : ''}'
          '</div><br>$innerHtml</div>';
    }

    final senderLabel = _escapeHtml(
      reference.originalSender?.formattedLabel ?? 'Unknown',
    );
    final dateLabel = _escapeHtml(
      reference.originalSentAt?.toUtc().toIso8601String() ?? 'Unknown',
    );
    return '$userHtml<div class="gmail_quote">'
        '<div class="gmail_attr">On $dateLabel, $senderLabel wrote:</div>'
        '<blockquote class="gmail_quote" style="margin:0 0 0 .8ex;border-left:1px solid #ccc;padding-left:1ex">'
        '$innerHtml</blockquote></div>';
  }

  static List<String> _nextReferences(EmailMessageReference ref) {
    final next = List<String>.from(ref.references);
    final msgId = ref.originalMessageId?.trim();
    if (msgId != null && msgId.isNotEmpty && !next.contains(msgId)) {
      next.add(msgId);
    }
    return List<String>.unmodifiable(next);
  }

  static String _prefixSubject(String subject, String prefix) {
    final trimmed = subject.trim();
    if (trimmed.isEmpty) return prefix;
    if (trimmed.toLowerCase().startsWith(prefix.toLowerCase())) {
      return trimmed;
    }
    return '$prefix $trimmed';
  }

  static String _originalCleanPlainText(EmailMessageReference ref) {
    return EmailBodyFormatter.parse(
      plainText: ref.originalPlainText,
      html: ref.originalHtmlBody,
    ).mainBody;
  }

  static String _quotedReplyBlock(EmailMessageReference ref) {
    final original = _originalCleanPlainText(ref);
    if (original.isEmpty) return '';
    final senderLabel = ref.originalSender?.formattedLabel ?? 'Unknown';
    final dateLabel =
        ref.originalSentAt?.toUtc().toIso8601String() ?? 'Unknown';
    final quotedLines = original
        .split('\n')
        .map((line) => '> $line')
        .join('\n');
    return 'On $dateLabel, $senderLabel wrote:\n$quotedLines';
  }

  static String _forwardedBody(EmailMessageReference ref) {
    final senderLabel = ref.originalSender?.formattedLabel ?? 'Unknown';
    final dateLabel =
        ref.originalSentAt?.toUtc().toIso8601String() ?? 'Unknown';
    final toLabel = ref.originalTo.map((r) => r.formattedLabel).join(', ');
    final original = _originalCleanPlainText(ref);
    return '---------- Forwarded message ---------\n'
        'From: $senderLabel\n'
        'Date: $dateLabel\n'
        'Subject: ${ref.originalSubject}\n'
        '${toLabel.isNotEmpty ? 'To: $toLabel\n' : ''}'
        '\n$original';
  }

  static String _escapeHtml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
  }
}
