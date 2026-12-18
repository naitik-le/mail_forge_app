import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';

final _draftFilterProvider =
    NotifierProvider.autoDispose<_DraftFilterNotifier, EmailSearchFilter>(
      _DraftFilterNotifier.new,
    );

class _DraftFilterNotifier extends Notifier<EmailSearchFilter> {
  @override
  EmailSearchFilter build() => const EmailSearchFilter();

  void seed(EmailSearchFilter initial) {
    state = initial;
  }

  void update(EmailSearchFilter next) {
    state = next;
  }
}

/// Modal bottom sheet for editing [EmailSearchFilter] without `setState()`.
class SearchFilterSheet extends ConsumerWidget {
  const SearchFilterSheet({
    super.key,
    required this.initialFilter,
    required this.accounts,
    required this.mailboxesByAccount,
    required this.onApply,
  });

  final EmailSearchFilter initialFilter;
  final List<EmailAccount> accounts;
  final Map<String, List<EmailMailbox>> mailboxesByAccount;
  final ValueChanged<EmailSearchFilter> onApply;

  static Future<void> show(
    BuildContext context, {
    required EmailSearchFilter initialFilter,
    required List<EmailAccount> accounts,
    required Map<String, List<EmailMailbox>> mailboxesByAccount,
    required ValueChanged<EmailSearchFilter> onApply,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => ProviderScope(
        overrides: [
          _draftFilterProvider.overrideWith(
            () => _SeededDraftFilterNotifier(initialFilter),
          ),
        ],
        child: SearchFilterSheet(
          initialFilter: initialFilter,
          accounts: accounts,
          mailboxesByAccount: mailboxesByAccount,
          onApply: onApply,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(_draftFilterProvider);
    final notifier = ref.read(_draftFilterProvider.notifier);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final availableMailboxes = filter.accountId != null
        ? (mailboxesByAccount[filter.accountId!] ?? const <EmailMailbox>[])
        : const <EmailMailbox>[];

    return Padding(
      padding: EdgeInsets.only(
        left: AppLayout.spacingMd,
        right: AppLayout.spacingMd,
        top: AppLayout.spacingMd,
        bottom:
            MediaQuery.of(context).viewInsets.bottom + AppLayout.spacingLg,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  'Search Filters',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: filter.hasActiveFilters
                      ? () => notifier.update(filter.clearAll())
                      : null,
                  child: const Text('Clear all'),
                ),
              ],
            ),
            const SizedBox(height: AppLayout.spacingSm),
            Text('Read status', style: theme.textTheme.labelLarge),
            const SizedBox(height: AppLayout.spacingXs),
            SegmentedButton<ReadStatusFilter>(
              segments: const [
                ButtonSegment(value: ReadStatusFilter.all, label: Text('All')),
                ButtonSegment(
                  value: ReadStatusFilter.unread,
                  label: Text('Unread'),
                ),
                ButtonSegment(
                  value: ReadStatusFilter.read,
                  label: Text('Read'),
                ),
              ],
              selected: {filter.readStatus},
              onSelectionChanged: (selection) {
                notifier.update(filter.copyWith(readStatus: selection.first));
              },
            ),
            const SizedBox(height: AppLayout.spacingMd),
            Wrap(
              spacing: AppLayout.spacingSm,
              runSpacing: AppLayout.spacingXs,
              children: [
                FilterChip(
                  label: const Text('Starred'),
                  selected: filter.starredOnly,
                  onSelected: (value) =>
                      notifier.update(filter.copyWith(starredOnly: value)),
                ),
                FilterChip(
                  label: const Text('Has attachments'),
                  selected: filter.hasAttachments,
                  onSelected: (value) =>
                      notifier.update(filter.copyWith(hasAttachments: value)),
                ),
              ],
            ),
            const SizedBox(height: AppLayout.spacingMd),
            TextFormField(
              key: ValueKey('from-${filter.from ?? ''}'),
              initialValue: filter.from ?? '',
              decoration: const InputDecoration(
                labelText: 'From',
                hintText: 'Sender name or email',
                prefixIcon: Icon(Icons.person_outline),
              ),
              onChanged: (value) => notifier.update(
                filter.copyWith(
                  from: value.trim().isEmpty ? null : value.trim(),
                  clearFrom: value.trim().isEmpty,
                ),
              ),
            ),
            const SizedBox(height: AppLayout.spacingSm),
            TextFormField(
              key: ValueKey('to-${filter.to ?? ''}'),
              initialValue: filter.to ?? '',
              decoration: const InputDecoration(
                labelText: 'To',
                hintText: 'Recipient email',
                prefixIcon: Icon(Icons.alternate_email),
              ),
              onChanged: (value) => notifier.update(
                filter.copyWith(
                  to: value.trim().isEmpty ? null : value.trim(),
                  clearTo: value.trim().isEmpty,
                ),
              ),
            ),
            const SizedBox(height: AppLayout.spacingMd),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final now = DateTime.now();
                      final range = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(now.year - 10),
                        lastDate: now,
                        initialDateRange:
                            filter.dateFrom != null && filter.dateTo != null
                            ? DateTimeRange(
                                start: filter.dateFrom!,
                                end: filter.dateTo!,
                              )
                            : null,
                      );
                      if (range != null) {
                        notifier.update(
                          filter.copyWith(
                            dateFrom: range.start,
                            dateTo: range.end,
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.date_range_outlined),
                    label: Text(
                      filter.dateFrom != null && filter.dateTo != null
                          ? '${DateTimeUtils.formatMessageTimestamp(filter.dateFrom!)} - ${DateTimeUtils.formatMessageTimestamp(filter.dateTo!)}'
                          : 'Select date range',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                if (filter.dateFrom != null || filter.dateTo != null) ...[
                  const SizedBox(width: AppLayout.spacingXs),
                  IconButton(
                    tooltip: 'Clear date range',
                    onPressed: () => notifier.update(
                      filter.copyWith(clearDateFrom: true, clearDateTo: true),
                    ),
                    icon: Icon(Icons.close, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
            if (accounts.isNotEmpty) ...[
              const SizedBox(height: AppLayout.spacingMd),
              DropdownButtonFormField<String?>(
                initialValue: filter.accountId,
                decoration: const InputDecoration(
                  labelText: 'Account',
                  prefixIcon: Icon(Icons.account_circle_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All Accounts'),
                  ),
                  for (final account in accounts)
                    DropdownMenuItem<String?>(
                      value: account.id,
                      child: Text(
                        account.emailAddress,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  notifier.update(
                    filter.copyWith(
                      accountId: value,
                      clearAccountId: value == null,
                      clearMailboxPath: true,
                    ),
                  );
                },
              ),
            ],
            if (availableMailboxes.isNotEmpty) ...[
              const SizedBox(height: AppLayout.spacingSm),
              DropdownButtonFormField<String?>(
                initialValue: filter.mailboxPath,
                decoration: const InputDecoration(
                  labelText: 'Folder',
                  prefixIcon: Icon(Icons.folder_outlined),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Inbox (Default)'),
                  ),
                  for (final mailbox in availableMailboxes.where(
                    (m) => m.isSelectable,
                  ))
                    DropdownMenuItem<String?>(
                      value: mailbox.encodedPath,
                      child: Text(
                        mailbox.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) {
                  notifier.update(
                    filter.copyWith(
                      mailboxPath: value,
                      clearMailboxPath: value == null,
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: AppLayout.spacingLg),
            FilledButton(
              onPressed: () {
                onApply(filter);
                Navigator.of(context).pop();
              },
              child: const Text('Apply Filters'),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeededDraftFilterNotifier extends _DraftFilterNotifier {
  _SeededDraftFilterNotifier(this._initial);

  final EmailSearchFilter _initial;

  @override
  EmailSearchFilter build() => _initial;
}
