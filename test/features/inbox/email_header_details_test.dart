import 'package:enough_mail/enough_mail.dart' as em;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/inbox/presentation/screens/inbox_home_screen.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/imap/enough_mail_imap_service.dart';
import 'package:mail_forge/services/email/models/email_message.dart';

void main() {
  group('EnoughMailImapService.mapMimeMessage header parsing', () {
    final imap = EnoughMailImapService();

    test('parses From, multiple To/Cc, Bcc, Reply-To, Date, Subject without using quotedBody', () {
      final rawMime = '''
From: "Alice Sender" <alice@example.com>
To: "Bob One" <bob1@example.com>, bob2@example.com
Cc: "Carol Cc" <carol@example.com>, dave@example.com
Bcc: secret@example.com
Reply-To: "Support Desk" <support@example.com>
Subject: Re: Quarterly Review
Date: Tue, 15 Dec 2026 10:30:00 +0000
Message-ID: <msg-1@example.com>
In-Reply-To: <msg-0@example.com>
MIME-Version: 1.0
Content-Type: text/plain; charset="utf-8"

Latest reply text.

On 1 May 2024 at 12:00 pm, fake@quoted.com <fake@quoted.com> wrote:
> From: "Fake Quoted" <fake@quoted.com>
> To: "Wrong Recipient" <wrong@quoted.com>
> Cc: "Wrong Cc" <wrongcc@quoted.com>
> Subject: Old Quoted Subject
> Original body
'''.replaceAll('\n', '\r\n');

      final mime = em.MimeMessage.parseFromText(rawMime);
      final parsed = imap.mapMimeMessage(mime);

      expect(parsed.from.single.emailAddress, 'alice@example.com');
      expect(parsed.from.single.displayName, 'Alice Sender');
      expect(parsed.to.map((p) => p.emailAddress), ['bob1@example.com', 'bob2@example.com']);
      expect(parsed.cc.map((p) => p.emailAddress), ['carol@example.com', 'dave@example.com']);
      expect(parsed.bcc.map((p) => p.emailAddress), ['secret@example.com']);
      expect(parsed.replyTo.single.emailAddress, 'support@example.com');
      expect(parsed.replyTo.single.displayName, 'Support Desk');
      expect(parsed.subject, 'Re: Quarterly Review');
      expect(parsed.sentAt?.toUtc(), DateTime.utc(2026, 12, 15, 10, 30));
      expect(parsed.messageId, '<msg-1@example.com>');
      expect(parsed.inReplyTo, '<msg-0@example.com>');
    });

    test('handles missing/empty optional headers gracefully on multipart HTML + attachment', () {
      final rawMime = '''
From: sender@example.com
Subject: Fwd: Report
Date: Tue, 15 Dec 2026 11:00:00 +0000
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="BOUNDARY"

--BOUNDARY
Content-Type: text/html; charset="utf-8"

<p>Forwarded HTML content</p>
--BOUNDARY
Content-Type: application/pdf; name="report.pdf"
Content-Disposition: attachment; filename="report.pdf"
Content-Transfer-Encoding: base64

JVBERi0xLjQK
--BOUNDARY--
'''.replaceAll('\n', '\r\n');

      final mime = em.MimeMessage.parseFromText(rawMime);
      final parsed = imap.mapMimeMessage(mime);

      expect(parsed.from.single.emailAddress, 'sender@example.com');
      expect(parsed.to, isEmpty);
      expect(parsed.cc, isEmpty);
      expect(parsed.bcc, isEmpty);
      expect(parsed.replyTo, isEmpty);
      expect(parsed.htmlBody, contains('Forwarded HTML content'));
      expect(parsed.hasAttachments, isTrue);
      expect(parsed.attachments.first.fileName, 'report.pdf');
    });
  });

  group('Gmail-style expandable message details UI', () {
    testWidgets('expands to show From, Reply-To, To, Cc, Bcc, Date, Subject and omits missing fields', (tester) async {
      final fullMsg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'Sent',
        messageKey: 'uid:10',
        sequenceId: 10,
        uid: 10,
        subject: 'Project Sync',
        senderName: 'Alice',
        senderEmail: 'alice@example.com',
        preview: 'Hello team',
        receivedAt: DateTime.utc(2026, 12, 15, 10, 30),
        isRead: true,
        isStarred: false,
        hasAttachments: false,
        to: const [
          EmailParticipant(emailAddress: 'bob@example.com', displayName: 'Bob'),
          EmailParticipant(emailAddress: 'carol@example.com'),
        ],
        cc: const [EmailParticipant(emailAddress: 'dave@example.com', displayName: 'Dave')],
        bcc: const [EmailParticipant(emailAddress: 'hidden@example.com')],
        replyTo: const [EmailParticipant(emailAddress: 'reply@example.com')],
      );

      final minimalMsg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:11',
        sequenceId: 11,
        uid: 11,
        subject: 'Minimal Mail',
        senderName: 'noreply@example.com',
        senderEmail: 'noreply@example.com',
        preview: 'Just body',
        receivedAt: DateTime.utc(2026, 12, 15, 9, 0),
        isRead: true,
        isStarred: false,
        hasAttachments: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [fullMsg, minimalMsg]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              readCachedBody: (msg) async => CachedEmailBody(
                accountId: msg.accountId,
                mailboxPath: msg.mailboxPath,
                messageKey: msg.messageKey,
                plainTextBody: msg.preview,
                cachedAt: DateTime.utc(2026, 12, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open full message sheet.
      await tester.tap(find.text('Project Sync'));
      await tester.pumpAndSettle();

      expect(find.text('to Bob, +2'), findsOneWidget);
      expect(find.text('Reply-To'), findsNothing);

      // Expand details.
      await tester.tap(find.text('to Bob, +2'));
      await tester.pumpAndSettle();

      expect(find.text('From'), findsOneWidget);
      expect(find.text('Reply-To'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);
      expect(find.text('Cc'), findsOneWidget);
      expect(find.text('Bcc'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Subject'), findsOneWidget);

      // Close sheet and open minimal message.
      Navigator.of(tester.element(find.text('From'))).pop();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Minimal Mail'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();

      expect(find.text('From'), findsOneWidget);
      expect(find.text('Reply-To'), findsNothing);
      expect(find.text('Cc'), findsNothing);
      expect(find.text('Bcc'), findsNothing);
    });

    testWidgets('renders structured historical quoted headers separately from current message', (tester) async {
      final msg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:99',
        sequenceId: 99,
        uid: 99,
        subject: 'RE: Trailing mail',
        senderName: 'Current Sender',
        senderEmail: 'current@example.com',
        preview: 'Trailing mail by user demo',
        receivedAt: DateTime.utc(2026, 12, 15, 12, 0),
        isRead: true,
        isStarred: false,
        hasAttachments: false,
        to: const [EmailParticipant(emailAddress: 'me@example.com')],
      );

      const fullBody = '''
Trailing mail by user demo

----------------------------------------

From: "Quoted Sender" <quoted@example.com>
Sent: 01/05/2024 11:24
To: "User One" <user@example.com>
Cc: "Demo" <demo@example.com>
Subject: Trailing mail by testuser 1

Original quoted body text.''';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [msg]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              readCachedBody: (_) async => CachedEmailBody(
                accountId: msg.accountId,
                mailboxPath: msg.mailboxPath,
                messageKey: msg.messageKey,
                plainTextBody: fullBody,
                cachedAt: DateTime.utc(2026, 12, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('RE: Trailing mail'));
      await tester.pumpAndSettle();

      // Current header still shows current sender, not quoted sender.
      expect(find.text('Current Sender'), findsWidgets);

      // Expand the quoted section via the "..." pill.
      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      expect(find.text('Quoted Sender'), findsOneWidget);
      expect(find.text('Sent'), findsOneWidget);
      expect(find.text('01/05/2024 11:24'), findsWidgets);
      expect(find.text('Original quoted body text.'), findsOneWidget);

      // Collapse the quoted header card.
      await tester.tap(find.text('Quoted Sender'));
      await tester.pumpAndSettle();
      expect(find.text('Sent'), findsNothing);
    });

    testWidgets('renders Gmail-style On...wrote quotedHeader as structured card without duplicate raw text', (tester) async {
      final msg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:100',
        sequenceId: 100,
        uid: 100,
        subject: 'Re: Test Trailing',
        senderName: 'Current Sender',
        senderEmail: 'current@example.com',
        preview: 'Latest reply.',
        receivedAt: DateTime.utc(2026, 12, 15, 12, 0),
        isRead: true,
        isStarred: false,
        hasAttachments: false,
        to: const [EmailParticipant(emailAddress: 'me@example.com')],
      );

      const rawQuotedLine =
          'On 30 April 2024 17:36:13 GMT+05:30, "test@hhpharma.com" <test@hhpharma.com> wrote:';
      const fullBody = 'Latest reply.\n\n$rawQuotedLine\n> Historical quoted content.';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [msg]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              readCachedBody: (_) async => CachedEmailBody(
                accountId: msg.accountId,
                mailboxPath: msg.mailboxPath,
                messageKey: msg.messageKey,
                plainTextBody: fullBody,
                cachedAt: DateTime.utc(2026, 12, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Re: Test Trailing'));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.more_horiz));
      await tester.pumpAndSettle();

      // Raw attribution line should NOT appear as plain body text.
      expect(find.text(rawQuotedLine), findsNothing);
      // Structured metadata and original quoted content ARE shown.
      expect(find.text('30 April 2024 17:36:13 GMT+05:30'), findsWidgets);
      expect(find.text('Historical quoted content.'), findsOneWidget);
    });

    testWidgets('tapping an email address in details panel opens profile sheet', (tester) async {
      final msg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:101',
        sequenceId: 101,
        uid: 101,
        subject: 'Profile Tap Test',
        senderName: 'Alice',
        senderEmail: 'alice@example.com',
        preview: 'Visit https://example.com. Thanks!',
        receivedAt: DateTime.utc(2026, 12, 15, 12, 0),
        isRead: true,
        isStarred: false,
        hasAttachments: false,
        to: const [EmailParticipant(emailAddress: 'bob@example.com', displayName: 'Bob')],
        cc: const [EmailParticipant(emailAddress: 'carol@example.com')],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [msg]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              readCachedBody: (_) async => CachedEmailBody(
                accountId: msg.accountId,
                mailboxPath: msg.mailboxPath,
                messageKey: msg.messageKey,
                plainTextBody: msg.preview,
                cachedAt: DateTime.utc(2026, 12, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Profile Tap Test'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('to Bob, +1'));
      await tester.pumpAndSettle();

      // Tap the Cc email address inside the expanded details panel.
      await tester.tapOnText(find.textRange.ofSubstring('carol@example.com'));
      await tester.pumpAndSettle();

      expect(find.text('Send Email'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
    });

    testWidgets('renders Gmail-style attachment cards and Image.network for HTML images', (tester) async {
      final msg = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:102',
        sequenceId: 102,
        uid: 102,
        subject: 'Attachments Test',
        senderName: 'Alice',
        senderEmail: 'alice@example.com',
        preview: 'See attached files.',
        receivedAt: DateTime.utc(2026, 12, 15, 12, 0),
        isRead: true,
        isStarred: false,
        hasAttachments: true,
        attachmentNamesText: 'invoice.pdf',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [msg]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              readCachedBody: (_) async => CachedEmailBody(
                accountId: msg.accountId,
                mailboxPath: msg.mailboxPath,
                messageKey: msg.messageKey,
                plainTextBody: 'See attached files.',
                htmlBody: '<p>See image:</p><img src="https://example.com/banner.png">',
                attachments: const [
                  EmailAttachmentMeta(
                    fileName: 'invoice.pdf',
                    mimeType: 'application/pdf',
                    sizeBytes: 2048,
                  ),
                ],
                cachedAt: DateTime.utc(2026, 12, 15),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Attachments Test'));
      await tester.pumpAndSettle();

      expect(find.text('invoice.pdf'), findsWidgets);
      expect(find.text('2.0 KB'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);

      // Tap attachment card to open info sheet.
      await tester.tap(find.text('invoice.pdf').last);
      await tester.pumpAndSettle();
      expect(find.text('Copy Filename'), findsOneWidget);
    });

    testWidgets('hides Date when receivedAt is null, shows Unknown sender, and runs thread-wide actions', (tester) async {
      final m1 = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'INBOX',
        messageKey: 'uid:201',
        sequenceId: 201,
        uid: 201,
        subject: 'Thread Action Test',
        preview: 'First message',
        isRead: false,
        isStarred: false,
        hasAttachments: false,
        messageId: '<m201@example.com>',
      );
      final m2 = CachedEmailMessage(
        accountId: 'acc-1',
        accountEmail: 'me@example.com',
        accountDisplayName: 'Me',
        mailboxPath: 'Sent',
        messageKey: 'uid:202',
        sequenceId: 202,
        uid: 202,
        subject: 'Re: Thread Action Test',
        preview: 'Second message',
        isRead: false,
        isStarred: false,
        hasAttachments: false,
        messageId: '<m202@example.com>',
        inReplyTo: '<m201@example.com>',
      );

      List<CachedEmailMessage>? markedReadTargets;
      List<CachedEmailMessage>? archivedTargets;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: InboxMessageList(
              inboxState: InboxViewState(messages: [m1, m2]),
              onRefresh: () async {},
              onLoadMore: () async {},
              onToggleRead: (_) {},
              onToggleStar: (_) {},
              onMarkThreadRead: (targets) => markedReadTargets = targets,
              onThreadAction: (targets, action) {
                if (action.type == EmailBulkActionType.archive) {
                  archivedTargets = targets;
                }
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unknown sender'), findsOneWidget);

      await tester.tap(find.text('Re: Thread Action Test'));
      await tester.pumpAndSettle();

      // Single bulk call for all messages in the thread.
      expect(markedReadTargets?.length, 2);

      // Expand details panel and verify Date row is omitted when receivedAt is null.
      await tester.tap(find.text('Details').last);
      await tester.pumpAndSettle();
      expect(find.text('Date'), findsNothing);

      // Archive applies to all messages of the thread.
      await tester.tap(find.byTooltip('Archive'));
      await tester.pumpAndSettle();
      expect(archivedTargets?.length, 2);
    });
  });
}
