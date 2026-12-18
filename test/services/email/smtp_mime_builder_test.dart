import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/email/smtp/enough_mail_smtp_service.dart';

void main() {
  group('EnoughMailSmtpService MIME builder', () {
    const service = EnoughMailSmtpService();

    test('includes subject, from, to, and plain-text body when htmlBody is null', () async {
      const request = EmailSendRequest(
        from: EmailParticipant(
          emailAddress: 'demo@hhpharma.com',
          displayName: 'Demo',
        ),
        to: [
          EmailParticipant(
            emailAddress: 'recipient@example.com',
            displayName: 'Recipient',
          ),
        ],
        subject: 'Hello World Subject',
        plainTextBody: 'This is the email description body.',
      );

      final mime = await service.buildMimeMessageForTest(request);
      expect(mime.decodeSubject(), 'Hello World Subject');
      expect(mime.from?.first.email, 'demo@hhpharma.com');
      expect(mime.to?.first.email, 'recipient@example.com');
      expect(mime.decodeTextPlainPart(), contains('This is the email description body.'));
    });

    test('includes both plain-text and HTML when htmlBody is provided', () async {
      const request = EmailSendRequest(
        from: EmailParticipant(emailAddress: 'demo@hhpharma.com'),
        to: [EmailParticipant(emailAddress: 'recipient@example.com')],
        subject: 'Multipart Subject',
        plainTextBody: 'Plain body',
        htmlBody: '<p>HTML body</p>',
      );

      final mime = await service.buildMimeMessageForTest(request);
      expect(mime.decodeSubject(), 'Multipart Subject');
      expect(mime.decodeTextPlainPart(), contains('Plain body'));
      expect(mime.decodeTextHtmlPart(), contains('<p>HTML body</p>'));
    });
  });
}
