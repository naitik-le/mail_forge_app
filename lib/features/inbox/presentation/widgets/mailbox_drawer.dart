import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/mailbox_role_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

/// Drawer displaying account-isolated standard, custom, and nested mailboxes.
class MailboxDrawer extends StatelessWidget {
  const MailboxDrawer({
    super.key,
    required this.accounts,
    required this.isUnified,
    required this.selectedAccountId,
    required this.selectedMailboxPath,
    required this.mailboxes,
    required this.isRefreshingMailboxes,
    required this.onSelectUnified,
    required this.onSelectAccount,
    required this.onSelectMailbox,
    required this.onRefreshMailboxes,
  });

  final List<EmailAccount> accounts;
  final bool isUnified;
  final String? selectedAccountId;
  final String selectedMailboxPath;
  final List<EmailMailbox> mailboxes;
  final bool isRefreshingMailboxes;
  final VoidCallback onSelectUnified;
  final ValueChanged<String> onSelectAccount;
  final ValueChanged<String> onSelectMailbox;
  final VoidCallback onRefreshMailboxes;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final orderedMailboxes = _sortMailboxes(mailboxes);
    final effectiveAccountId = selectedAccountId ?? (accounts.length == 1 ? accounts.first.id : null);
    final activeAccount = accounts.cast<EmailAccount?>().firstWhere((a) => a?.id == effectiveAccountId, orElse: () => null);
    final canBrowseFolders = effectiveAccountId != null && (!isUnified || accounts.length == 1);

    return Drawer(
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, AppLayout.spacingMd, AppLayout.spacingSm, AppLayout.spacingMd),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerLow,
                border: Border(bottom: BorderSide(color: colorScheme.outlineVariant)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(AppLayout.radiusMd),
                    ),
                    child: Icon(Icons.folder_outlined, color: colorScheme.primary, size: 22),
                  ),
                  const SizedBox(width: AppLayout.spacingMd),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Mailboxes', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        if (activeAccount != null)
                          Text(
                            activeAccount.emailAddress,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                          )
                        else if (accounts.length > 1)
                          Text('All Accounts', style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  if (canBrowseFolders)
                    IconButton(
                      onPressed: isRefreshingMailboxes ? null : onRefreshMailboxes,
                      tooltip: 'Refresh folders',
                      icon: isRefreshingMailboxes ? const CustomLoader.inline() : const Icon(Icons.refresh),
                    ),
                ],
              ),
            ),
            Expanded(
              child: canBrowseFolders && orderedMailboxes.isEmpty && accounts.length == 1
                  ? NoDataWidget(
                      icon: Icons.folder_off_outlined,
                      title: isRefreshingMailboxes ? 'Loading folders...' : 'No folders yet',
                      subtitle: isRefreshingMailboxes
                          ? 'Fetching your mailbox folders from the IMAP server.'
                          : 'Tap below to fetch folders from your email server.',
                      actionLabel: isRefreshingMailboxes ? null : 'Refresh Folders',
                      actionIcon: Icons.refresh,
                      onAction: isRefreshingMailboxes ? null : onRefreshMailboxes,
                    )
                  : ListView(
                      padding: const EdgeInsets.symmetric(vertical: AppLayout.spacingSm, horizontal: AppLayout.spacingSm),
                      children: [
                        if (accounts.length > 1) ...[
                          const _DrawerSectionLabel(label: 'Accounts'),
                          ListTile(
                            leading: const Icon(Icons.all_inbox_outlined),
                            title: const Text('All Accounts (Unified)'),
                            selected: isUnified,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
                            onTap: () {
                              Navigator.of(context).pop();
                              onSelectUnified();
                            },
                          ),
                          for (final account in accounts)
                            ListTile(
                              leading: const Icon(Icons.alternate_email),
                              title: Text(account.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(account.emailAddress, maxLines: 1, overflow: TextOverflow.ellipsis),
                              selected: !isUnified && selectedAccountId == account.id,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
                              onTap: () {
                                Navigator.of(context).pop();
                                onSelectAccount(account.id);
                              },
                            ),
                          const Divider(height: AppLayout.spacingLg),
                        ],
                        _DrawerSectionLabel(label: isUnified && accounts.length > 1 ? 'Select an account to browse all folders' : 'Folders'),
                        if (isUnified && accounts.length > 1)
                          ListTile(
                            leading: const Icon(Icons.inbox_outlined),
                            title: const Text('Inbox'),
                            selected: selectedMailboxPath == 'INBOX',
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
                            onTap: () {
                              Navigator.of(context).pop();
                              onSelectMailbox('INBOX');
                            },
                          )
                        else if (orderedMailboxes.isEmpty)
                          NoDataWidget(
                            icon: Icons.folder_off_outlined,
                            title: isRefreshingMailboxes ? 'Loading folders...' : 'No folders yet',
                            subtitle: isRefreshingMailboxes
                                ? 'Fetching your mailbox folders from the IMAP server.'
                                : 'Tap below to fetch folders from your email server.',
                            actionLabel: isRefreshingMailboxes ? null : 'Refresh Folders',
                            actionIcon: Icons.refresh,
                            onAction: isRefreshingMailboxes ? null : onRefreshMailboxes,
                          )
                        else
                          for (final mailbox in orderedMailboxes)
                            _MailboxTile(
                              mailbox: mailbox,
                              isSelected:
                                  mailbox.encodedPath == selectedMailboxPath || (selectedMailboxPath == 'INBOX' && mailbox.role == MailboxRole.inbox),
                              onTap: mailbox.isSelectable
                                  ? () {
                                      Navigator.of(context).pop();
                                      onSelectMailbox(mailbox.encodedPath);
                                    }
                                  : null,
                            ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<EmailMailbox> _sortMailboxes(List<EmailMailbox> input) {
    final sorted = List<EmailMailbox>.from(input);
    sorted.sort((a, b) {
      final orderA = MailboxRoleConfig.of(a.role).sortOrder;
      final orderB = MailboxRoleConfig.of(b.role).sortOrder;
      if (orderA != orderB) return orderA.compareTo(orderB);
      return a.encodedPath.toLowerCase().compareTo(b.encodedPath.toLowerCase());
    });
    return sorted;
  }
}

class _DrawerSectionLabel extends StatelessWidget {
  const _DrawerSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, AppLayout.spacingXs, AppLayout.spacingMd, AppLayout.spacingXs),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _MailboxTile extends StatelessWidget {
  const _MailboxTile({required this.mailbox, required this.isSelected, required this.onTap});

  final EmailMailbox mailbox;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final indent = (mailbox.depth.clamp(0, 4)) * 16.0;

    return Padding(
      padding: EdgeInsets.only(left: indent),
      child: ListTile(
        enabled: mailbox.isSelectable,
        selected: isSelected,
        selectedTileColor: colorScheme.secondary.withValues(alpha: 0.2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
        leading: Icon(
          MailboxRoleConfig.of(mailbox.role).icon,
          size: 20,
          color: isSelected ? colorScheme.primary : (mailbox.isSelectable ? colorScheme.onSurfaceVariant : colorScheme.outline),
        ),
        title: Text(
          mailbox.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelLarge?.copyWith(
            color: isSelected ? colorScheme.primary : colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        trailing: mailbox.unreadCount > 0
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? colorScheme.primary : colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${mailbox.unreadCount}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isSelected ? colorScheme.onPrimary : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : null,
        onTap: onTap,
      ),
    );
  }
}
