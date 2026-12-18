import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';

/// Indicates whether search results came from the IMAP server or local cache.
enum SearchResultOrigin { server, localCache, mixed }

/// Paginated search result returned by [InboxRepository.searchMessages].
@immutable
class EmailSearchResult {
  const EmailSearchResult({
    required this.messages,
    required this.origin,
    this.totalCount,
    this.hasMore = false,
    this.page = 1,
    this.note,
  });

  final List<CachedEmailMessage> messages;
  final SearchResultOrigin origin;
  final int? totalCount;
  final bool hasMore;
  final int page;
  final String? note;

  EmailSearchResult copyWith({
    List<CachedEmailMessage>? messages,
    SearchResultOrigin? origin,
    int? totalCount,
    bool clearTotalCount = false,
    bool? hasMore,
    int? page,
    String? note,
    bool clearNote = false,
  }) {
    return EmailSearchResult(
      messages: messages ?? this.messages,
      origin: origin ?? this.origin,
      totalCount: clearTotalCount ? null : (totalCount ?? this.totalCount),
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      note: clearNote ? null : (note ?? this.note),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailSearchResult &&
        listEquals(other.messages, messages) &&
        other.origin == origin &&
        other.totalCount == totalCount &&
        other.hasMore == hasMore &&
        other.page == page &&
        other.note == note;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(messages),
    origin,
    totalCount,
    hasMore,
    page,
    note,
  );
}
