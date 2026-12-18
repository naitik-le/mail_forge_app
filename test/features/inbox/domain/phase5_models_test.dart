import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

void main() {
  group('EmailSearchFilter', () {
    test('copyWith updates individual and multiple fields and clears nullable fields explicitly', () {
      final dateFrom = DateTime(2026, 1, 1);
      final dateTo = DateTime(2026, 1, 31);
      final initial = EmailSearchFilter(
        readStatus: ReadStatusFilter.unread,
        starredOnly: true,
        hasAttachments: true,
        from: 'alice@example.com',
        to: 'bob@example.com',
        dateFrom: dateFrom,
        dateTo: dateTo,
        accountId: 'acc-1',
        mailboxPath: 'INBOX',
      );

      expect(initial.hasActiveFilters, isTrue);
      expect(initial.activeFilterCount, 8);

      final updated = initial.copyWith(
        readStatus: ReadStatusFilter.read,
        clearFrom: true,
        clearDateFrom: true,
        clearDateTo: true,
      );
      expect(updated.readStatus, ReadStatusFilter.read);
      expect(updated.from, isNull);
      expect(updated.dateFrom, isNull);
      expect(updated.dateTo, isNull);
      // Unchanged fields preserved:
      expect(updated.starredOnly, isTrue);
      expect(updated.hasAttachments, isTrue);
      expect(updated.to, 'bob@example.com');
      expect(updated.accountId, 'acc-1');
      expect(updated.mailboxPath, 'INBOX');

      final clearedAccount = updated.copyWith(
        clearAccountId: true,
        clearMailboxPath: true,
        clearTo: true,
      );
      expect(clearedAccount.accountId, isNull);
      expect(clearedAccount.mailboxPath, isNull);
      expect(clearedAccount.to, isNull);

      final clearedAll = initial.clearAll();
      expect(clearedAll, const EmailSearchFilter());
      expect(clearedAll.hasActiveFilters, isFalse);
    });

    test('equality and hashCode reflect field values', () {
      const a = EmailSearchFilter(
        readStatus: ReadStatusFilter.unread,
        from: 'a@example.com',
      );
      const b = EmailSearchFilter(
        readStatus: ReadStatusFilter.unread,
        from: 'a@example.com',
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  group('EmailMailbox', () {
    test('computes nested depth and parentPath and supports copyWith', () {
      const nested = EmailMailbox(
        name: 'Receipts',
        encodedPath: 'Work/Finance/Receipts',
        pathSeparator: '/',
        uidValidity: 42,
      );
      expect(nested.depth, 2);
      expect(nested.parentPath, 'Work/Finance');

      final cleared = nested.copyWith(unreadCount: 3, clearUidValidity: true);
      expect(cleared.unreadCount, 3);
      expect(cleared.uidValidity, isNull);
      expect(cleared.name, 'Receipts');
    });
  });

  group('EmailSearchQuery, EmailSearchResult, EmailBulkAction, CachedEmailMessage', () {
    test('copyWith preserves unchanged fields and supports explicit clearing', () {
      const query = EmailSearchQuery(
        text: 'invoice',
        filter: EmailSearchFilter(starredOnly: true),
        page: 2,
      );
      final nextQuery = query.copyWith(page: 3);
      expect(nextQuery.text, 'invoice');
      expect(nextQuery.filter.starredOnly, isTrue);
      expect(nextQuery.page, 3);

      const action = EmailBulkAction(
        type: EmailBulkActionType.moveToFolder,
        targetMailboxPath: 'Archive',
      );
      expect(action.isDestructive, isFalse);
      final clearedAction = action.copyWith(
        type: EmailBulkActionType.deletePermanently,
        clearTargetMailboxPath: true,
      );
      expect(clearedAction.isDestructive, isTrue);
      expect(clearedAction.targetMailboxPath, isNull);

      const result = EmailSearchResult(
        messages: <CachedEmailMessage>[],
        origin: SearchResultOrigin.server,
        totalCount: 10,
        note: 'Partial',
      );
      final clearedResult = result.copyWith(
        clearTotalCount: true,
        clearNote: true,
      );
      expect(clearedResult.totalCount, isNull);
      expect(clearedResult.note, isNull);
    });
  });
}
