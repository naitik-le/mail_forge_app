import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/attachment_validator.dart';
import 'package:mail_forge/core/validation/email_compose_validator.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

void main() {
  group('AttachmentValidator comprehensive', () {
    test('returns provider-specific byte limits', () {
      expect(
        AttachmentValidator.maxTotalBytesForProvider('google'),
        25 * 1024 * 1024,
      );
      expect(
        AttachmentValidator.maxTotalBytesForProvider('yahoo'),
        25 * 1024 * 1024,
      );
      expect(
        AttachmentValidator.maxTotalBytesForProvider('microsoft'),
        20 * 1024 * 1024,
      );
      expect(
        AttachmentValidator.maxTotalBytesForProvider('zoho'),
        20 * 1024 * 1024,
      );
      expect(
        AttachmentValidator.maxTotalBytesForProvider('custom'),
        AttachmentValidator.defaultMaxTotalBytes,
      );
    });

    test('blocks all unsafe extensions case-insensitively and negative sizes', () {
      for (final ext in AttachmentValidator.blockedExtensions) {
        expect(
          () => AttachmentValidator.validateAttachment(
            EmailAttachment(
              id: 'id-$ext',
              fileName: 'payload.${ext.toUpperCase()}',
              mimeType: 'application/octet-stream',
              sizeBytes: 10,
            ),
            checkFileExists: false,
          ),
          throwsA(isA<ValidationFailure>()),
        );
      }

      expect(
        () => AttachmentValidator.validateAttachment(
          const EmailAttachment(
            id: 'neg',
            fileName: 'doc.pdf',
            mimeType: 'application/pdf',
            sizeBytes: -1,
          ),
          checkFileExists: false,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('accepts existing real file and rejects null/empty file path', () async {
      final tempDir = await Directory.systemTemp.createTemp('mailforge_att_');
      addTearDown(() => tempDir.delete(recursive: true));
      final file = File('${tempDir.path}/report.pdf');
      await file.writeAsBytes([1, 2, 3, 4]);

      expect(
        () => AttachmentValidator.validateAttachment(
          EmailAttachment(
            id: 'ok',
            fileName: 'report.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 4,
            filePath: file.path,
          ),
          checkFileExists: true,
        ),
        returnsNormally,
      );

      expect(
        () => AttachmentValidator.validateAttachment(
          const EmailAttachment(
            id: 'empty-path',
            fileName: 'report.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 4,
            filePath: '  ',
          ),
          checkFileExists: true,
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('validates exact boundary vs 1-byte-over total size', () {
      const limit = 1024;
      expect(
        () => AttachmentValidator.validateTotalSize(const [
          EmailAttachment(
            id: 'a',
            fileName: 'a.txt',
            mimeType: 'text/plain',
            sizeBytes: 512,
          ),
          EmailAttachment(
            id: 'b',
            fileName: 'b.txt',
            mimeType: 'text/plain',
            sizeBytes: 512,
          ),
        ], maxTotalBytes: limit),
        returnsNormally,
      );

      expect(
        () => AttachmentValidator.validateTotalSize(const [
          EmailAttachment(
            id: 'a',
            fileName: 'a.txt',
            mimeType: 'text/plain',
            sizeBytes: 1025,
          ),
        ], maxTotalBytes: limit),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('infers MIME types across known extensions and falls back cleanly', () {
      expect(AttachmentValidator.inferMimeType('file.pdf'), 'application/pdf');
      expect(AttachmentValidator.inferMimeType('img.PNG'), 'image/png');
      expect(AttachmentValidator.inferMimeType('pic.jpg'), 'image/jpeg');
      expect(AttachmentValidator.inferMimeType('pic.jpeg'), 'image/jpeg');
      expect(AttachmentValidator.inferMimeType('anim.gif'), 'image/gif');
      expect(AttachmentValidator.inferMimeType('photo.webp'), 'image/webp');
      expect(AttachmentValidator.inferMimeType('note.txt'), 'text/plain');
      expect(AttachmentValidator.inferMimeType('data.csv'), 'text/csv');
      expect(AttachmentValidator.inferMimeType('page.html'), 'text/html');
      expect(AttachmentValidator.inferMimeType('page.htm'), 'text/html');
      expect(AttachmentValidator.inferMimeType('cfg.json'), 'application/json');
      expect(AttachmentValidator.inferMimeType('arc.zip'), 'application/zip');
      expect(AttachmentValidator.inferMimeType('old.doc'), 'application/msword');
      expect(
        AttachmentValidator.inferMimeType('new.docx'),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      expect(
        AttachmentValidator.inferMimeType('old.xls'),
        'application/vnd.ms-excel',
      );
      expect(
        AttachmentValidator.inferMimeType('new.xlsx'),
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      expect(
        AttachmentValidator.inferMimeType('noext'),
        'application/octet-stream',
      );
      expect(
        AttachmentValidator.inferMimeType('trailingdot.'),
        'application/octet-stream',
      );
    });
  });

  group('EmailComposeValidator comprehensive', () {
    test('detects and sanitizes header injection characters', () {
      expect(EmailComposeValidator.containsHeaderInjection('Hello\r\nWorld'), isTrue);
      expect(EmailComposeValidator.containsHeaderInjection('Hello\x00World'), isTrue);
      expect(EmailComposeValidator.containsHeaderInjection('Hello\x7FWorld'), isTrue);
      expect(EmailComposeValidator.containsHeaderInjection('Normal Subject'), isFalse);

      expect(
        EmailComposeValidator.sanitizeHeaderText('  Re: Test\r\nBcc: x\n  '),
        'Re: Test  Bcc: x',
      );
    });

    test('parses quoted display names, bare angles, and rejects empty input', () {
      final quoted = EmailComposeValidator.parseAndValidateRecipient(
        '"Alice Smith" <alice@example.com>',
      );
      expect(quoted.displayName, 'Alice Smith');
      expect(quoted.emailAddress, 'alice@example.com');

      final emptyDisplay = EmailComposeValidator.parseAndValidateRecipient(
        '"" <bob@example.com>',
      );
      expect(emptyDisplay.displayName, isNull);
      expect(emptyDisplay.emailAddress, 'bob@example.com');

      expect(
        () => EmailComposeValidator.parseAndValidateRecipient('   '),
        throwsA(isA<ValidationFailure>()),
      );
    });

    test('validateDraftForSend enforces recipients, header safety, and content', () {
      final now = DateTime.utc(2026, 12, 10);
      final base = EmailDraft(
        id: 'd-1',
        accountId: 'acc-1',
        createdAt: now,
        updatedAt: now,
      );

      // No recipients
      expect(
        () => EmailComposeValidator.validateDraftForSend(base),
        throwsA(isA<ValidationFailure>()),
      );

      // Recipient header injection in displayName
      expect(
        () => EmailComposeValidator.validateDraftForSend(
          base.copyWith(
            to: const [
              EmailRecipient(
                emailAddress: 'ok@example.com',
                displayName: 'Bad\r\nName',
              ),
            ],
            subject: 'Hi',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Subject header injection
      expect(
        () => EmailComposeValidator.validateDraftForSend(
          base.copyWith(
            to: const [EmailRecipient(emailAddress: 'ok@example.com')],
            subject: 'Hi\nBcc: bad@example.com',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Empty subject, body, and attachments
      expect(
        () => EmailComposeValidator.validateDraftForSend(
          base.copyWith(
            bcc: const [EmailRecipient(emailAddress: 'ok@example.com')],
            subject: '   ',
            plainTextBody: '  ',
          ),
        ),
        throwsA(isA<ValidationFailure>()),
      );

      // Valid with HTML-only body
      expect(
        () => EmailComposeValidator.validateDraftForSend(
          base.copyWith(
            cc: const [EmailRecipient(emailAddress: 'ok@example.com')],
            htmlBody: '<p>Hi</p>',
          ),
        ),
        returnsNormally,
      );

      // Valid with attachment-only draft
      expect(
        () => EmailComposeValidator.validateDraftForSend(
          base.copyWith(
            to: const [EmailRecipient(emailAddress: 'ok@example.com')],
            attachments: const [
              EmailAttachment(
                id: 'att-1',
                fileName: 'doc.pdf',
                mimeType: 'application/pdf',
                sizeBytes: 10,
              ),
            ],
          ),
        ),
        returnsNormally,
      );
    });
  });
}
