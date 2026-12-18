import 'package:flutter/foundation.dart';

/// Read-status filter options for email search.
enum ReadStatusFilter { all, unread, read }

/// Immutable filter configuration for email search.
///
/// Supports explicit clearing of optional nullable fields via `clear*` flags.
@immutable
class EmailSearchFilter {
  const EmailSearchFilter({
    this.readStatus = ReadStatusFilter.all,
    this.starredOnly = false,
    this.hasAttachments = false,
    this.from,
    this.to,
    this.dateFrom,
    this.dateTo,
    this.accountId,
    this.mailboxPath,
  });

  final ReadStatusFilter readStatus;
  final bool starredOnly;
  final bool hasAttachments;
  final String? from;
  final String? to;
  final DateTime? dateFrom;
  final DateTime? dateTo;
  final String? accountId;
  final String? mailboxPath;

  bool get hasActiveFilters => activeFilterCount > 0;

  int get activeFilterCount {
    var count = 0;
    if (readStatus != ReadStatusFilter.all) count++;
    if (starredOnly) count++;
    if (hasAttachments) count++;
    if (from != null && from!.trim().isNotEmpty) count++;
    if (to != null && to!.trim().isNotEmpty) count++;
    if (dateFrom != null || dateTo != null) count++;
    if (accountId != null && accountId!.trim().isNotEmpty) count++;
    if (mailboxPath != null && mailboxPath!.trim().isNotEmpty) count++;
    return count;
  }

  EmailSearchFilter clearAll() => const EmailSearchFilter();

  EmailSearchFilter copyWith({
    ReadStatusFilter? readStatus,
    bool? starredOnly,
    bool? hasAttachments,
    String? from,
    bool clearFrom = false,
    String? to,
    bool clearTo = false,
    DateTime? dateFrom,
    bool clearDateFrom = false,
    DateTime? dateTo,
    bool clearDateTo = false,
    String? accountId,
    bool clearAccountId = false,
    String? mailboxPath,
    bool clearMailboxPath = false,
  }) {
    return EmailSearchFilter(
      readStatus: readStatus ?? this.readStatus,
      starredOnly: starredOnly ?? this.starredOnly,
      hasAttachments: hasAttachments ?? this.hasAttachments,
      from: clearFrom ? null : (from ?? this.from),
      to: clearTo ? null : (to ?? this.to),
      dateFrom: clearDateFrom ? null : (dateFrom ?? this.dateFrom),
      dateTo: clearDateTo ? null : (dateTo ?? this.dateTo),
      accountId: clearAccountId ? null : (accountId ?? this.accountId),
      mailboxPath: clearMailboxPath ? null : (mailboxPath ?? this.mailboxPath),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailSearchFilter &&
        other.readStatus == readStatus &&
        other.starredOnly == starredOnly &&
        other.hasAttachments == hasAttachments &&
        other.from == from &&
        other.to == to &&
        other.dateFrom == dateFrom &&
        other.dateTo == dateTo &&
        other.accountId == accountId &&
        other.mailboxPath == mailboxPath;
  }

  @override
  int get hashCode => Object.hash(
    readStatus,
    starredOnly,
    hasAttachments,
    from,
    to,
    dateFrom,
    dateTo,
    accountId,
    mailboxPath,
  );
}
