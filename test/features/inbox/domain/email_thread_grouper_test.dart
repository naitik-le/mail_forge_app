import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/services/email_thread_grouper.dart';

CachedEmailMessage _msg({
  required String accountId,
  required String key,
  required String subject,
  required DateTime receivedAt,
  String senderName = 'Demo',
  String senderEmail = 'demo@hhpharma.com',
  bool isRead = true,
  bool isStarred = false,
  String? messageId,
  String? inReplyTo,
  List<String> references = const <String>[],
}) {
  return CachedEmailMessage(
    accountId: accountId,
    accountEmail: '$accountId@example.com',
    accountDisplayName: accountId,
    mailboxPath: 'INBOX',
    messageKey: key,
    sequenceId: receivedAt.millisecondsSinceEpoch,
    subject: subject,
    senderName: senderName,
    senderEmail: senderEmail,
    preview: 'Body of $key',
    receivedAt: receivedAt,
    isRead: isRead,
    isStarred: isStarred,
    hasAttachments: false,
    messageId: messageId,
    inReplyTo: inReplyTo,
    references: references,
  );
}

void main() {
  group('EmailThreadGrouper', () {
    test('groups messages by RFC 5322 Message-ID, In-Reply-To, and References', () {
      final t1 = DateTime.utc(2026, 12, 9, 10, 0);
      final t2 = DateTime.utc(2026, 12, 9, 11, 0);
      final t3 = DateTime.utc(2026, 12, 9, 12, 0);

      final threads = EmailThreadGrouper.group([
        _msg(
          accountId: 'acc1',
          key: 'm3',
          subject: 'Re: Testing demo',
          receivedAt: t3,
          senderName: 'Demo',
          isRead: false,
          messageId: '<m3@hhpharma.com>',
          inReplyTo: '<m2@letsenkindle.com>',
          references: const ['<m1@hhpharma.com>', '<m2@letsenkindle.com>'],
        ),
        _msg(
          accountId: 'acc1',
          key: 'm1',
          subject: 'Testing demo',
          receivedAt: t1,
          senderName: 'Demo',
          messageId: '<m1@hhpharma.com>',
        ),
        _msg(
          accountId: 'acc1',
          key: 'm2',
          subject: 'Re: Testing demo',
          receivedAt: t2,
          senderName: 'Naitik',
          senderEmail: 'naitik@letsenkindle.com',
          isStarred: true,
          messageId: '<m2@letsenkindle.com>',
          inReplyTo: '<m1@hhpharma.com>',
        ),
      ]);

      expect(threads, hasLength(1));
      final thread = threads.first;
      expect(thread.messageCount, 3);
      expect(thread.messages.map((m) => m.messageKey), ['m1', 'm2', 'm3']);
      expect(thread.latestMessage.messageKey, 'm3');
      expect(thread.hasUnread, isTrue);
      expect(thread.isStarred, isTrue);
      expect(thread.participantsSummary, 'Demo, Naitik');
    });

    test('falls back to normalized subject when headers are absent', () {
      final t1 = DateTime.utc(2026, 12, 9, 10, 0);
      final t2 = DateTime.utc(2026, 12, 9, 11, 0);

      final threads = EmailThreadGrouper.group([
        _msg(accountId: 'acc1', key: 'a', subject: 'Testing demo', receivedAt: t1),
        _msg(accountId: 'acc1', key: 'b', subject: 'Re: Fwd: Testing demo', receivedAt: t2),
      ]);

      expect(threads, hasLength(1));
      expect(threads.first.messageCount, 2);
    });

    test('never merges threads across different accounts', () {
      final t1 = DateTime.utc(2026, 12, 9, 10, 0);
      final t2 = DateTime.utc(2026, 12, 9, 11, 0);

      final threads = EmailThreadGrouper.group([
        _msg(
          accountId: 'acc1',
          key: 'a',
          subject: 'Testing demo',
          receivedAt: t1,
          messageId: '<same@id>',
        ),
        _msg(
          accountId: 'acc2',
          key: 'b',
          subject: 'Re: Testing demo',
          receivedAt: t2,
          inReplyTo: '<same@id>',
        ),
      ]);

      expect(threads, hasLength(2));
      expect(threads[0].accountId, 'acc2');
      expect(threads[1].accountId, 'acc1');
    });

    test('does not merge messages with distinct Message-IDs and no In-Reply-To/References', () {
      final t1 = DateTime.utc(2026, 12, 9, 10, 0);
      final t2 = DateTime.utc(2026, 12, 9, 11, 0);

      final threads = EmailThreadGrouper.group([
        _msg(
          accountId: 'acc1',
          key: 'a',
          subject: 'Weekly Update',
          receivedAt: t1,
          messageId: '<thread-1@example.com>',
        ),
        _msg(
          accountId: 'acc1',
          key: 'b',
          subject: 'Re: Weekly Update',
          receivedAt: t2,
          messageId: '<thread-2@example.com>',
        ),
      ]);

      expect(threads, hasLength(2));
    });

    test('groups Inbox and Sent messages of the same account by Message-ID/In-Reply-To', () {
      final t1 = DateTime.utc(2026, 12, 9, 10, 0);
      final t2 = DateTime.utc(2026, 12, 9, 11, 0);

      final inboxMsg = _msg(
        accountId: 'acc1',
        key: 'uid:1',
        subject: 'Proposal',
        receivedAt: t1,
        messageId: '<m1@example.com>',
      );
      final sentReply = CachedEmailMessage(
        accountId: 'acc1',
        accountEmail: 'acc1@example.com',
        accountDisplayName: 'acc1',
        mailboxPath: 'Sent',
        messageKey: 'uid:2',
        sequenceId: 2,
        subject: 'Re: Proposal',
        senderName: 'Me',
        senderEmail: 'acc1@example.com',
        preview: 'Sent reply',
        receivedAt: t2,
        isRead: true,
        isStarred: false,
        hasAttachments: false,
        messageId: '<m2@example.com>',
        inReplyTo: '<m1@example.com>',
        references: const ['<m1@example.com>'],
      );

      final threads = EmailThreadGrouper.group([sentReply, inboxMsg]);
      expect(threads, hasLength(1));
      expect(threads.first.messageCount, 2);
      expect(threads.first.messages.map((m) => m.mailboxPath), ['INBOX', 'Sent']);
    });

    test('handles nullable sender and receivedAt without fake values', () {
      final msg = CachedEmailMessage(
        accountId: 'acc1',
        accountEmail: 'acc1@example.com',
        accountDisplayName: 'acc1',
        mailboxPath: 'INBOX',
        messageKey: 'seq:1',
        sequenceId: 1,
        subject: 'No metadata',
        preview: 'Body',
        isRead: true,
        isStarred: false,
        hasAttachments: false,
      );

      final threads = EmailThreadGrouper.group([msg]);
      expect(threads, hasLength(1));
      expect(threads.first.latestMessage.displaySender, 'Unknown sender');
      expect(threads.first.latestMessage.receivedAt, isNull);
    });
  });
}
