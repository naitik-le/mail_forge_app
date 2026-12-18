import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';

/// A Gmail-style conversation thread grouping related [CachedEmailMessage]s
/// within a single account.
@immutable
class EmailThread {
  const EmailThread({required this.threadId, required this.accountId, required this.messages});

  final String threadId;
  final String accountId;

  /// Chronologically ordered messages (oldest first, latest last).
  final List<CachedEmailMessage> messages;

  CachedEmailMessage get latestMessage => messages.last;
  int get messageCount => messages.length;
  bool get isMultiMessage => messages.length > 1;
  bool get hasUnread => messages.any((m) => !m.isRead);
  bool get isStarred => messages.any((m) => m.isStarred);
  bool get hasAttachments => messages.any((m) => m.hasAttachments);
  String get subject => latestMessage.subject;

  /// Unique participant display names in order of appearance, like Gmail.
  String get participantsSummary {
    final seen = <String>{};
    final names = <String>[];
    for (final msg in messages) {
      final rawName = msg.displaySender;
      final key = rawName.toLowerCase();
      if (rawName.isNotEmpty && seen.add(key)) {
        names.add(rawName);
      }
    }
    if (names.isEmpty) return 'Unknown sender';
    if (names.length <= 2) return names.join(', ');
    return '${names.first}, ${names[1]} +${names.length - 2}';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailThread && other.threadId == threadId && other.accountId == accountId && listEquals(other.messages, messages);
  }

  @override
  int get hashCode => Object.hash(threadId, accountId, Object.hashAll(messages));
}
