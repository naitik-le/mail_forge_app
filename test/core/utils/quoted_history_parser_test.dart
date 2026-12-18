import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/utils/quoted_history_parser.dart';

void main() {
  group('QuotedHistoryParser.parseRecipientList', () {
    test('handles quoted commas, semicolons, and missing display names', () {
      const raw =
          '"Doe, John" <john@example.com>; jane@example.com, "Alice" <alice@example.com>';
      final list = QuotedHistoryParser.parseRecipientList(raw);

      expect(list, hasLength(3));
      expect(list[0].displayName, 'Doe, John');
      expect(list[0].emailAddress, 'john@example.com');
      expect(list[1].displayName, isNull);
      expect(list[1].emailAddress, 'jane@example.com');
      expect(list[2].displayName, 'Alice');
      expect(list[2].emailAddress, 'alice@example.com');
    });
  });

  group('QuotedHistoryParser.parse client formats', () {
    test('parses Gmail attribution and forwarded header block', () {
      const text = '''
---------- Forwarded message ---------
From: Alice <alice@example.com>
Date: Tue, Dec 15, 2026 at 10:30 AM
Subject: Contract Draft
To: "Doe, Bob" <bob@example.com>, carol@example.com

Please review attached contract.''';

      final entries = QuotedHistoryParser.parse(text);
      expect(entries, hasLength(1));
      expect(entries.first.senderName, 'Alice');
      expect(entries.first.senderEmail, 'alice@example.com');
      expect(entries.first.sent, 'Tue, Dec 15, 2026 at 10:30 AM');
      expect(entries.first.subject, 'Contract Draft');
      expect(entries.first.to.map((p) => p.emailAddress), ['bob@example.com', 'carol@example.com']);
      expect(entries.first.body, 'Please review attached contract.');
    });

    test('parses Outlook Original Message block', () {
      const text = '''
-----Original Message-----
From: "Test User" <test@hhpharma.com>
Sent: 01/05/2024 11:24
To: user@hhpharma.com; second@hhpharma.com
Cc: demo@hhpharma.com
Subject: Trailing mail

Outlook body content.''';

      final entries = QuotedHistoryParser.parse(text);
      expect(entries, hasLength(1));
      expect(entries.first.senderName, 'Test User');
      expect(entries.first.senderEmail, 'test@hhpharma.com');
      expect(entries.first.sent, '01/05/2024 11:24');
      expect(entries.first.to.map((p) => p.emailAddress), ['user@hhpharma.com', 'second@hhpharma.com']);
      expect(entries.first.cc.map((p) => p.emailAddress), ['demo@hhpharma.com']);
      expect(entries.first.subject, 'Trailing mail');
      expect(entries.first.body, 'Outlook body content.');
    });

    test('parses Apple Mail Begin forwarded message and On...at...wrote:', () {
      const attr = 'On 15 Dec 2026, at 10:30 AM, Alice <alice@example.com> wrote:';
      final entries = QuotedHistoryParser.parse('Apple Mail quoted line.', initialAttribution: attr);

      expect(entries, hasLength(1));
      expect(entries.first.senderName, 'Alice');
      expect(entries.first.senderEmail, 'alice@example.com');
      expect(entries.first.sent, '15 Dec 2026, at 10:30 AM');
      expect(entries.first.body, 'Apple Mail quoted line.');
    });

    test('parses Thunderbird On MM/DD/YYYY HH:MM AM wrote: format', () {
      const attr = 'On 12/15/2026 10:30 AM, Bob <bob@example.com> wrote:';
      final entries = QuotedHistoryParser.parse('Thunderbird body.', initialAttribution: attr);

      expect(entries, hasLength(1));
      expect(entries.first.senderName, 'Bob');
      expect(entries.first.senderEmail, 'bob@example.com');
      expect(entries.first.sent, '12/15/2026 10:30 AM');
      expect(entries.first.body, 'Thunderbird body.');
    });

    test('parses AquaMail GMT+05:30 attribution format', () {
      const attr = 'On 30 April 2024 17:36:13 GMT+05:30, "test@hhpharma.com" <test@hhpharma.com> wrote:';
      final entries = QuotedHistoryParser.parse('AquaMail body.', initialAttribution: attr);

      expect(entries, hasLength(1));
      expect(entries.first.senderName, isNull);
      expect(entries.first.senderEmail, 'test@hhpharma.com');
      expect(entries.first.sent, '30 April 2024 17:36:13 GMT+05:30');
      expect(entries.first.body, 'AquaMail body.');
    });

    test('returns empty list for unrecognized quote text without dropping content', () {
      final entries = QuotedHistoryParser.parse('Plain quoted line without headers.');
      expect(entries, isEmpty);
    });
  });
}
