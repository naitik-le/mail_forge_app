import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_router.dart';
import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/theme/app_colors.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';

/// Multi-account management screen for viewing, switching default,
/// reconnecting, editing, and removing configured email accounts.
class AccountsManagementScreen extends ConsumerWidget {
  const AccountsManagementScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accountsAsync = ref.watch(accountsProvider);

    return AppScaffold(
      title: 'Email Accounts',
      actions: [
        IconButton(
          onPressed: () =>
              Navigator.of(context).pushNamed(AppRoutes.addAccount),
          icon: const Icon(Icons.add),
          tooltip: 'Add Email Account',
        ),
      ],
      body: accountsAsync.when(
        loading: () => const CustomLoader(),
        error: (error, _) => AppCard(
          child: NoDataWidget(
            icon: Icons.error_outline,
            title: 'Failed to load accounts',
            subtitle: ErrorMessageMapper.toUserMessage(
              error,
              fallback: 'Could not load your email accounts. Please try again.',
            ),
            actionLabel: 'Retry',
            onAction: () => ref.read(accountsProvider.notifier).reload(),
          ),
        ),
        data: (accounts) {
          if (accounts.isEmpty) {
            return AppCard(
              child: NoDataWidget(
                icon: Icons.person_add_outlined,
                title: 'No accounts configured',
                subtitle:
                    'Connect Gmail, Outlook, Yahoo, Zoho, or any custom IMAP/SMTP account.',
                actionLabel: 'Add Email Account',
                actionIcon: Icons.add,
                onAction: () =>
                    Navigator.of(context).pushNamed(AppRoutes.addAccount),
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                title: 'Connected Accounts (${accounts.length})',
                subtitle:
                    'Manage default account, connection health, and settings.',
                trailing: AppButton(
                  label: 'Add',
                  icon: Icons.add,
                  onPressed: () =>
                      Navigator.of(context).pushNamed(AppRoutes.addAccount),
                ),
              ),
              const SizedBox(height: AppLayout.spacingMd),
              for (final account in accounts) ...[
                _AccountManagementCard(account: account),
                const SizedBox(height: AppLayout.spacingMd),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _AccountManagementCard extends ConsumerWidget {
  const _AccountManagementCard({required this.account});

  final EmailAccount account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final notifier = ref.read(accountsProvider.notifier);

    final (statusLabel, statusColor) = switch (account.status) {
      AccountConnectionStatus.connected => ('Connected', AppColors.success),
      AccountConnectionStatus.authRequired => (
        'Auth Required',
        AppColors.warning,
      ),
      AccountConnectionStatus.error => ('Error', colorScheme.error),
      AccountConnectionStatus.disconnected => (
        'Disconnected',
        colorScheme.outline,
      ),
      AccountConnectionStatus.unverified => ('Unverified', colorScheme.outline),
    };

    return AppCard(
      onTap: () => Navigator.of(
        context,
      ).pushNamed(AppRoutes.accountDetails, arguments: account.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.displayName,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      account.emailAddress,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              if (account.isDefault)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Default',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppLayout.spacingSm),
          Wrap(
            spacing: AppLayout.spacingSm,
            runSpacing: AppLayout.spacingXs,
            children: [
              Chip(
                label: Text(statusLabel),
                avatar: Icon(Icons.circle, size: 10, color: statusColor),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(account.providerInfo.displayName),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: AppLayout.spacingMd),
          Wrap(
            spacing: AppLayout.spacingSm,
            runSpacing: AppLayout.spacingSm,
            children: [
              if (!account.isDefault)
                AppButton(
                  label: 'Set Default',
                  variant: AppButtonVariant.secondary,
                  onPressed: () async {
                    await notifier.setDefaultAccount(account.id);
                    if (context.mounted) {
                      AppSnackBar.showSuccess(
                        context,
                        message: '${account.emailAddress} set as default.',
                      );
                    }
                  },
                ),
              AppButton(
                label: 'Reconnect',
                variant: AppButtonVariant.secondary,
                onPressed: () async {
                  try {
                    await notifier.reconnectAccount(account.id);
                    if (context.mounted) {
                      AppSnackBar.showSuccess(
                        context,
                        message: 'Reconnected ${account.emailAddress}.',
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AppSnackBar.showError(
                        context,
                        message: ErrorMessageMapper.toUserMessage(e),
                      );
                    }
                  }
                },
              ),
              AppButton(
                label: 'Remove',
                variant: AppButtonVariant.secondary,
                onPressed: () async {
                  await notifier.removeAccount(account.id);
                  if (context.mounted) {
                    AppSnackBar.showInfo(
                      context,
                      message: 'Removed ${account.emailAddress}.',
                    );
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
