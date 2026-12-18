import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';

/// Account details and editing screen for inspecting configuration,
/// reconnecting, setting default, or removing an account.
class AccountDetailsScreen extends ConsumerWidget {
  const AccountDetailsScreen({super.key, this.accountId});

  final String? accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts =
        ref.watch(accountsProvider).value ?? const <EmailAccount>[];
    final account = accounts.cast<EmailAccount?>().firstWhere(
      (a) => a?.id == accountId,
      orElse: () => null,
    );

    if (account == null) {
      return AppScaffold(
        title: 'Account Details',
        body: AppCard(
          child: NoDataWidget(
            icon: Icons.manage_accounts_outlined,
            title: 'Account not found',
            subtitle: 'This account may have been removed.',
            actionLabel: 'Back',
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ),
      );
    }

    final notifier = ref.read(accountsProvider.notifier);

    return AppScaffold(
      title: account.displayName,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(
                  title: account.emailAddress,
                  subtitle: 'Provider: ${account.providerInfo.displayName}',
                ),
                const SizedBox(height: AppLayout.spacingMd),
                Text('Status: ${account.status.name}'),
                const SizedBox(height: AppLayout.spacingXs),
                Text(
                  'Incoming: ${account.incomingServer.hostname}:${account.incomingServer.port} (${account.incomingServer.securityMode.name})',
                ),
                const SizedBox(height: AppLayout.spacingXs),
                Text(
                  'Outgoing: ${account.outgoingServer.hostname}:${account.outgoingServer.port} (${account.outgoingServer.securityMode.name})',
                ),
                const SizedBox(height: AppLayout.spacingXs),
                Text('Auth Method: ${account.authReference.method.name}'),
              ],
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          AppCard(
            child: Wrap(
              spacing: AppLayout.spacingSm,
              runSpacing: AppLayout.spacingSm,
              children: [
                if (!account.isDefault)
                  AppButton(
                    label: 'Set as Default',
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
                  label: 'Remove Account',
                  variant: AppButtonVariant.secondary,
                  onPressed: () async {
                    await notifier.removeAccount(account.id);
                    if (context.mounted) {
                      AppSnackBar.showInfo(
                        context,
                        message: 'Removed ${account.emailAddress}.',
                      );
                      Navigator.of(context).maybePop();
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
