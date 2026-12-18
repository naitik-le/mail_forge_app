import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_thread.dart';

/// Groups [CachedEmailMessage]s into account-isolated [EmailThread]s
/// using RFC 5322 (`Message-ID`, `In-Reply-To`, `References`) headers with a
/// normalized-subject fallback, matching Gmail conversation behavior.
abstract final class EmailThreadGrouper {
  static final RegExp _subjectPrefixRegex = RegExp(r'^(?:\s*(?:re|fwd?|aw)\s*(?:\[\d+\])?:\s*)+', caseSensitive: false);

  /// Normalizes a subject by stripping leading `Re:`, `Fwd:`, `Fw:` prefixes.
  static String normalizeSubject(String subject) {
    return subject.replaceFirst(_subjectPrefixRegex, '').replaceAll(RegExp(r'\s+'), ' ').trim().toLowerCase();
  }

  /// Groups [messages] into [EmailThread]s sorted by latest message descending.
  static List<EmailThread> group(List<CachedEmailMessage> messages) {
    if (messages.isEmpty) return const <EmailThread>[];

    // Group strictly per accountId so unified views never merge across accounts.
    final byAccount = <String, List<CachedEmailMessage>>{};
    for (final msg in messages) {
      byAccount.putIfAbsent(msg.accountId, () => <CachedEmailMessage>[]).add(msg);
    }

    final threads = <EmailThread>[];
    for (final entry in byAccount.entries) {
      threads.addAll(_groupAccountMessages(entry.key, entry.value));
    }

    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    threads.sort((a, b) {
      final dateCmp = (b.latestMessage.receivedAt ?? epoch).compareTo(a.latestMessage.receivedAt ?? epoch);
      if (dateCmp != 0) return dateCmp;
      return b.latestMessage.sequenceId.compareTo(a.latestMessage.sequenceId);
    });

    return List<EmailThread>.unmodifiable(threads);
  }

  static List<EmailThread> _groupAccountMessages(String accountId, List<CachedEmailMessage> items) {
    final parent = List<int>.generate(items.length, (i) => i);

    int find(int x) {
      while (parent[x] != x) {
        parent[x] = parent[parent[x]];
        x = parent[x];
      }
      return x;
    }

    void union(int a, int b) {
      final ra = find(a);
      final rb = find(b);
      if (ra != rb) parent[rb] = ra;
    }

    // 1. Union by RFC 5322 Message-ID / In-Reply-To / References.
    final idOwner = <String, int>{};
    for (var i = 0; i < items.length; i++) {
      final msg = items[i];
      final headerIds = <String>[
        if (msg.messageId != null && msg.messageId!.trim().isNotEmpty) msg.messageId!.trim().toLowerCase(),
        if (msg.inReplyTo != null && msg.inReplyTo!.trim().isNotEmpty) msg.inReplyTo!.trim().toLowerCase(),
        for (final ref in msg.references)
          if (ref.trim().isNotEmpty) ref.trim().toLowerCase(),
      ];

      for (final id in headerIds) {
        final existing = idOwner[id];
        if (existing == null) {
          idOwner[id] = i;
        } else {
          union(existing, i);
        }
      }
    }

    // 2. Fallback union by normalized subject only when threading headers are missing.
    final subjectOwner = <String, int>{};
    for (var i = 0; i < items.length; i++) {
      final msg = items[i];
      final hasThreadingHeaders =
          (msg.messageId != null && msg.messageId!.trim().isNotEmpty) ||
          (msg.inReplyTo != null && msg.inReplyTo!.trim().isNotEmpty) ||
          msg.references.any((r) => r.trim().isNotEmpty);
      if (hasThreadingHeaders) continue;

      final norm = normalizeSubject(msg.subject);
      if (norm.isEmpty || norm == '(no subject)') continue;
      final existing = subjectOwner[norm];
      if (existing == null) {
        subjectOwner[norm] = i;
      } else {
        union(existing, i);
      }
    }

    final buckets = <int, List<CachedEmailMessage>>{};
    for (var i = 0; i < items.length; i++) {
      buckets.putIfAbsent(find(i), () => <CachedEmailMessage>[]).add(items[i]);
    }

    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final result = <EmailThread>[];
    for (final bucket in buckets.values) {
      bucket.sort((a, b) {
        final dateCmp = (a.receivedAt ?? epoch).compareTo(b.receivedAt ?? epoch);
        if (dateCmp != 0) return dateCmp;
        return a.sequenceId.compareTo(b.sequenceId);
      });
      final root = bucket.first;
      result.add(
        EmailThread(
          threadId: '$accountId::thread::${root.messageKey}',
          accountId: accountId,
          messages: List<CachedEmailMessage>.unmodifiable(bucket),
        ),
      );
    }

    return result;
  }
}
