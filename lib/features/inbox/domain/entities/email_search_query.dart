import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';

/// Execution strategy for an email search query.
enum SearchSource { serverAndLocal, localOnly, serverOnly }

/// Immutable search query combining free-text terms, [EmailSearchFilter], and pagination.
@immutable
class EmailSearchQuery {
  const EmailSearchQuery({
    this.text = '',
    this.filter = const EmailSearchFilter(),
    this.page = 1,
    this.pageSize = 25,
    this.source = SearchSource.serverAndLocal,
  });

  final String text;
  final EmailSearchFilter filter;
  final int page;
  final int pageSize;
  final SearchSource source;

  bool get hasCriteria => text.trim().isNotEmpty || filter.hasActiveFilters;

  EmailSearchQuery copyWith({
    String? text,
    EmailSearchFilter? filter,
    int? page,
    int? pageSize,
    SearchSource? source,
  }) {
    return EmailSearchQuery(
      text: text ?? this.text,
      filter: filter ?? this.filter,
      page: page ?? this.page,
      pageSize: pageSize ?? this.pageSize,
      source: source ?? this.source,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailSearchQuery &&
        other.text == text &&
        other.filter == filter &&
        other.page == page &&
        other.pageSize == pageSize &&
        other.source == source;
  }

  @override
  int get hashCode => Object.hash(text, filter, page, pageSize, source);
}
