import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';

void main() {
  group('EmailBodyFormatter', () {
    test('separates Gmail-style multi-line reply from quoted section', () {
      const raw =
          'I got it.\n\nOn Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote:\n> Need to test Mail Forge.\n> Line 2';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.mainBody, 'I got it.');
      expect(
        parts.quotedHeader,
        'On Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote:',
      );
      expect(parts.quotedBody, 'Need to test Mail Forge.\nLine 2');
      expect(parts.hasQuote, isTrue);
    });

    test('separates flattened single-line reply preview into mainBody and quote', () {
      const raw =
          'I got it. On Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote: > Need to test Mail Forge. > >';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.mainBody, 'I got it.');
      expect(parts.hasQuote, isTrue);
      expect(parts.quotedBody, contains('Need to test Mail Forge.'));
    });

    test('converts HTML body to readable text when plainText is null', () {
      const html =
          '<div>Hello team,<br><br>Line two.<br></div><blockquote>On Mon wrote:<br>&gt; Old</blockquote>';
      final parts = EmailBodyFormatter.parse(html: html);

      expect(parts.mainBody, 'Hello team,\n\nLine two.');
      expect(parts.hasQuote, isTrue);
    });

    test('buildListPreview prioritizes mainBody without quoted tail', () {
      const raw =
          'I got it.\n\nOn Wed, Dec 9, 2026 at 4:59 PM demo@hhpharma.com <demo@hhpharma.com> wrote:\n> Need to test Mail Forge.';
      expect(EmailBodyFormatter.buildListPreview(plainText: raw), 'I got it.');
    });

    test('parses Outlook dashed-divider historical From/Sent/To/Cc/Subject block', () {
      const raw = '''
Trailing mail by user demo

Thanks & Regards
Demo User

----------------------------------------

From: "test@hhpharma.com" <test@hhpharma.com>
Sent: 01/05/2024 11:24
To: "user@hhpharma.com" <user@hhpharma.com>, second@hhpharma.com
Cc: "demo@hhpharma.com" <demo@hhpharma.com>
Subject: Trailing mail by testuser 1

Original trailing message content.''';

      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.mainBody, 'Trailing mail by user demo\n\nThanks & Regards\nDemo User');
      expect(parts.hasQuote, isTrue);
      expect(parts.quotedMessageHeader, isNotNull);
      expect(parts.quotedMessageHeader!.from, '"test@hhpharma.com" <test@hhpharma.com>');
      expect(parts.quotedMessageHeader!.sent, '01/05/2024 11:24');
      expect(parts.quotedMessageHeader!.to, '"user@hhpharma.com" <user@hhpharma.com>, second@hhpharma.com');
      expect(parts.quotedMessageHeader!.cc, '"demo@hhpharma.com" <demo@hhpharma.com>');
      expect(parts.quotedMessageHeader!.subject, 'Trailing mail by testuser 1');
      expect(parts.quotedContentBody, 'Original trailing message content.');
    });

    test('parses Gmail forwarded message header block with Date alias', () {
      const raw = '''
FYI, please review.

---------- Forwarded message ---------
From: Alice <alice@example.com>
Date: Tue, Dec 15, 2026 at 10:30 AM
Subject: Contract Draft
To: Bob <bob@example.com>

Please find the contract attached.''';

      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.mainBody, 'FYI, please review.');
      expect(parts.quotedHeader, '---------- Forwarded message ---------');
      expect(parts.quotedMessageHeader?.from, 'Alice <alice@example.com>');
      expect(parts.quotedMessageHeader?.sent, 'Tue, Dec 15, 2026 at 10:30 AM');
      expect(parts.quotedMessageHeader?.subject, 'Contract Draft');
      expect(parts.quotedMessageHeader?.to, 'Bob <bob@example.com>');
      expect(parts.quotedMessageHeader?.cc, isNull);
      expect(parts.quotedContentBody, 'Please find the contract attached.');
    });

    test('parses HTML quoted reply with historical headers without false positives', () {
      const html = '''
<div>See below.</div>
<blockquote>
  <div>From: Test &lt;test@example.com&gt;</div>
  <div>Sent: 2026-12-15 09:00</div>
  <div>To: Team &lt;team@example.com&gt;</div>
  <div>Subject: HTML Quote</div>
  <br>
  <div>Quoted HTML body.</div>
</blockquote>''';

      final parts = EmailBodyFormatter.parse(html: html);
      expect(parts.mainBody, 'See below.');
      expect(parts.quotedMessageHeader?.from, 'Test <test@example.com>');
      expect(parts.quotedMessageHeader?.sent, '2026-12-15 09:00');
      expect(parts.quotedMessageHeader?.to, 'Team <team@example.com>');
      expect(parts.quotedMessageHeader?.subject, 'HTML Quote');
      expect(parts.quotedContentBody, 'Quoted HTML body.');
    });

    test('does not treat single prose From: line as a quoted header block', () {
      const raw = 'Hello!\n\nOn Mon, Dec 1, 2026 at 9:00 AM a@b.com wrote:\n> From: our team, thank you!';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.hasQuote, isTrue);
      expect(parts.quotedMessageHeader, isNotNull);
      expect(parts.quotedMessageHeader!.senderEmail, 'a@b.com');
      expect(parts.quotedMessageHeader!.to, isNull);
      expect(parts.quotedBody, 'From: our team, thank you!');
    });

    test('parses supplied GMT+05:30 markdown-linkified quotedHeader into structured metadata', () {
      const raw =
          'Latest reply.\n\n'
          'On 30 April 2024 17:36:13 GMT+05:30, "[test@hhpharma.com](mailto:test@hhpharma.com)" [test@hhpharma.com](mailto:test@hhpharma.com) wrote:\n'
          '> Historical quoted content.';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.mainBody, 'Latest reply.');
      expect(parts.quotedMessageHeader, isNotNull);
      expect(parts.quotedMessageHeader!.senderEmail, 'test@hhpharma.com');
      expect(parts.quotedMessageHeader!.senderName, isNull);
      expect(parts.quotedMessageHeader!.sent, '30 April 2024 17:36:13 GMT+05:30');
      expect(parts.quotedContentBody, 'Historical quoted content.');
    });

    test('parses quotedHeader with distinct senderName, senderEmail, and timezone', () {
      const raw =
          'Got it.\n\n'
          'On 30 April 2024 17:36:13 GMT+05:30, "Alice Pharma" <alice@hhpharma.com> wrote:\n'
          '> Original message.';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.quotedMessageHeader?.senderName, 'Alice Pharma');
      expect(parts.quotedMessageHeader?.senderEmail, 'alice@hhpharma.com');
      expect(parts.quotedMessageHeader?.sent, '30 April 2024 17:36:13 GMT+05:30');
      expect(parts.quotedMessageHeader?.from, 'Alice Pharma <alice@hhpharma.com>');
    });

    test('handles incomplete or unrecognized On...wrote header safely without inventing metadata', () {
      const raw = 'Thanks.\n\nOn Mon wrote:\n> Old line.';
      final parts = EmailBodyFormatter.parse(plainText: raw);

      expect(parts.hasQuote, isTrue);
      expect(parts.quotedMessageHeader, isNull);
      expect(parts.quotedHeader, 'On Mon wrote:');
    });
  });
}
