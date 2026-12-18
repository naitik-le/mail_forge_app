import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/email_compose_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/domain/services/reply_forward_builder.dart';

EmailAccount _testAccount() {
  return const EmailAccount(
    id: 'acc-me',
    emailAddress: 'me@example.com',
    displayName: 'Me',
    username: 'me@example.com',
    incomingServer: ServerEndpointConfig(
      hostname: 'imap.example.com',
      port: 993,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: false,
      incomingProtocol: IncomingProtocol.imap,
    ),
    outgoingServer: ServerEndpointConfig(
      hostname: 'smtp.example.com',
      port: 465,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: true,
    ),
    authReference: EmailAuthReference(
      credentialKey: 'cred-me',
      method: EmailAuthMethod.password,
    ),
  );
}

void main() {
  group('EmailComposeValidator & ReplyForwardBuilder', () {
    test('parses valid recipients and rejects invalid or injected inputs', () {
      final parsed = EmailComposeValidator.parseAndValidateRecipient(
        'Alice <alice@example.com>',
      );
      expect(parsed.emailAddress, 'alice@example.com');
      expect(parsed.displayName, 'Alice');

      expect(
        () => EmailComposeValidator.parseAndValidateRecipient('not-an-email'),
        throwsA(isA<ValidationFailure>()),
      );
      expect(
        () => EmailComposeValidator.parseAndValidateRecipient(
          'alice@example.com\r\nBcc: evil@attacker.test',
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('deduplicates recipients case-insensitively', () {
      final deduped = EmailComposeValidator.deduplicateRecipients(const [
        EmailRecipient(emailAddress: 'Alice@example.com'),
        EmailRecipient(emailAddress: 'alice@example.com'),
        EmailRecipient(emailAddress: 'bob@example.com'),
      ]);
      expect(deduped.length, 2);
      expect(deduped.map((e) => e.emailAddress.toLowerCase()), [
        'alice@example.com',
        'bob@example.com',
      ]);
    });

    test(
      'Reply All excludes current account and preserves CC and threading',
      () {
        final account = _testAccount();
        final ref = EmailMessageReference(
          originalAccountId: account.id,
          originalMessageKey: 'uid:42',
          originalMessageId: '<orig-42@example.com>',
          references: const ['<root-1@example.com>'],
          originalSubject: 'Project Sync',
          originalSender: const EmailRecipient(
            emailAddress: 'sender@example.com',
            displayName: 'Sender',
          ),
          originalTo: const [
            EmailRecipient(emailAddress: 'ME@example.com'),
            EmailRecipient(emailAddress: 'teammate@example.com'),
          ],
          originalCc: const [
            EmailRecipient(emailAddress: 'cc1@example.com'),
            EmailRecipient(emailAddress: 'teammate@example.com'),
            EmailRecipient(emailAddress: 'me@example.com'),
          ],
          originalSentAt: DateTime.utc(2026, 12, 8, 9, 0),
          originalPlainText: 'Line 1\nLine 2',
        );

        final replyAll = ReplyForwardBuilder.build(
          account: account,
          mode: ComposeMode.replyAll,
          reference: ref,
        );

        expect(replyAll.subject, 'Re: Project Sync');
        expect(replyAll.to.map((r) => r.emailAddress.toLowerCase()), [
          'sender@example.com',
          'teammate@example.com',
        ]);
        expect(replyAll.cc.map((r) => r.emailAddress.toLowerCase()), [
          'cc1@example.com',
        ]);
        expect(replyAll.reference?.inReplyTo, '<orig-42@example.com>');
        expect(replyAll.plainTextBody, isEmpty);

        final outgoingReplyText = ReplyForwardBuilder.composeOutgoingPlainText(
          userPlainText: 'Got it, thanks!',
          mode: replyAll.mode,
          reference: replyAll.reference,
        );
        expect(outgoingReplyText, contains('Got it, thanks!'));
        expect(outgoingReplyText, contains('Line 1'));
        expect(outgoingReplyText, contains('Line 2'));

        final quotedRef = ref.copyWith(
          originalPlainText:
              'I got it. On Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote: > Need to test Mail Forge.',
        );
        final cleanReply = ReplyForwardBuilder.build(
          account: account,
          mode: ComposeMode.reply,
          reference: quotedRef,
        );
        expect(cleanReply.plainTextBody, isEmpty);
        final cleanOutgoing = ReplyForwardBuilder.composeOutgoingPlainText(
          userPlainText: 'Confirmed.',
          mode: cleanReply.mode,
          reference: cleanReply.reference,
        );
        expect(cleanOutgoing, contains('Confirmed.'));
        expect(cleanOutgoing, contains('I got it.'));

        final fwd = ReplyForwardBuilder.build(
          account: account,
          mode: ComposeMode.forward,
          reference: ref,
        );
        expect(fwd.subject, 'Fwd: Project Sync');
        expect(fwd.to, isEmpty);
        expect(fwd.reference?.inReplyTo, isNull);
        expect(fwd.plainTextBody, isEmpty);
        expect(
          ReplyForwardBuilder.composeOutgoingPlainText(
            userPlainText: 'FYI',
            mode: fwd.mode,
            reference: fwd.reference,
          ),
          contains('Forwarded message'),
        );
      },
    );

    test(
      'Reply All prefers Reply-To over From, appends Message-ID to References, and Forward keeps attachments',
      () {
        final account = _testAccount();
        const att = EmailAttachment(
          id: 'att-1',
          fileName: 'contract.pdf',
          mimeType: 'application/pdf',
          sizeBytes: 4096,
        );
        final ref = EmailMessageReference(
          originalAccountId: account.id,
          originalMessageKey: 'uid:99',
          originalMessageId: '<msg-99@example.com>',
          references: const ['<msg-1@example.com>'],
          originalSubject: 'Contract',
          originalSender: const EmailRecipient(emailAddress: 'noreply@example.com'),
          originalReplyTo: const [
            EmailRecipient(emailAddress: 'support@example.com', displayName: 'Support'),
          ],
          originalTo: const [EmailRecipient(emailAddress: 'me@example.com')],
          originalCc: const [EmailRecipient(emailAddress: 'legal@example.com')],
          originalPlainText: 'Full body text',
          originalAttachments: const [att],
        );

        final replyAll = ReplyForwardBuilder.build(
          account: account,
          mode: ComposeMode.replyAll,
          reference: ref,
        );

        expect(replyAll.to.map((r) => r.emailAddress), ['support@example.com']);
        expect(replyAll.cc.map((r) => r.emailAddress), ['legal@example.com']);
        expect(replyAll.reference?.inReplyTo, '<msg-99@example.com>');
        expect(replyAll.reference?.references, [
          '<msg-1@example.com>',
          '<msg-99@example.com>',
        ]);

        final fwd = ReplyForwardBuilder.build(
          account: account,
          mode: ComposeMode.forward,
          reference: ref,
        );
        expect(fwd.attachments, [att]);
      },
    );
  });
}
