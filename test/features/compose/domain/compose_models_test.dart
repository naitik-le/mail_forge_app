import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_composition_state.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/domain/entities/email_send_result.dart';

void main() {
  group('Compose Domain Models & copyWith()', () {
    test('EmailRecipient copyWith clears nullable displayName explicitly', () {
      const r = EmailRecipient(
        emailAddress: 'alice@example.com',
        displayName: 'Alice',
      );
      final unchanged = r.copyWith(emailAddress: 'alice2@example.com');
      expect(unchanged.displayName, 'Alice');

      final cleared = r.copyWith(displayName: null);
      expect(cleared.displayName, isNull);
      expect(cleared.emailAddress, 'alice@example.com');

      expect(
        const EmailRecipient(
          emailAddress: 'ALICE@example.com',
          displayName: 'Alice',
        ),
        r,
      );
    });

    test(
      'EmailDraft copyWith clears htmlBody/reference and round-trips JSON without secrets',
      () {
        final now = DateTime.utc(2026, 12, 8, 12, 0);
        final draft = EmailDraft(
          id: 'draft-1',
          accountId: 'acc-1',
          mode: ComposeMode.reply,
          to: const [EmailRecipient(emailAddress: 'bob@example.com')],
          cc: const [EmailRecipient(emailAddress: 'carol@example.com')],
          bcc: const [EmailRecipient(emailAddress: 'dave@example.com')],
          subject: 'Re: Status',
          plainTextBody: 'Hello Bob',
          htmlBody: '<p>Hello Bob</p>',
          isHtmlEnabled: true,
          attachments: const [
            EmailAttachment(
              id: 'att-1',
              fileName: 'report.pdf',
              mimeType: 'application/pdf',
              sizeBytes: 2048,
              filePath: '/tmp/report.pdf',
            ),
          ],
          reference: const EmailMessageReference(
            originalAccountId: 'acc-1',
            originalMessageKey: 'uid:10',
            originalMessageId: '<msg-10@example.com>',
            inReplyTo: '<msg-10@example.com>',
            references: ['<msg-1@example.com>', '<msg-10@example.com>'],
          ),
          createdAt: now,
          updatedAt: now,
        );

        final cleared = draft.copyWith(htmlBody: null, reference: null);
        expect(cleared.htmlBody, isNull);
        expect(cleared.reference, isNull);
        expect(cleared.subject, 'Re: Status');

        final json = draft.toJson();
        expect(json.containsKey('password'), isFalse);
        expect(json.containsKey('accessToken'), isFalse);
        expect(EmailDraft.fromJson(json), draft);
      },
    );

    test('EmailCompositionState copyWith clears nullable status fields', () {
      final now = DateTime.utc(2026, 12, 8, 12, 0);
      final state = EmailCompositionState(
        draft: EmailDraft(
          id: 'd1',
          accountId: 'a1',
          createdAt: now,
          updatedAt: now,
        ),
        status: ComposeStatus.sendFailed,
        sendProgress: 0.5,
        errorMessage: 'SMTP failed',
        draftStatusMessage: 'Draft saved',
        lastSavedAt: now,
        lastSendResult: EmailSendResult(
          accountId: 'a1',
          messageId: '<m1@example.com>',
          sentAt: now,
          recipientCount: 1,
        ),
      );

      final cleared = state.copyWith(
        status: ComposeStatus.editing,
        sendProgress: null,
        errorMessage: null,
        draftStatusMessage: null,
        lastSavedAt: null,
        lastSendResult: null,
      );

      expect(cleared.sendProgress, isNull);
      expect(cleared.errorMessage, isNull);
      expect(cleared.draftStatusMessage, isNull);
      expect(cleared.lastSavedAt, isNull);
      expect(cleared.lastSendResult, isNull);
    });
  });
}
