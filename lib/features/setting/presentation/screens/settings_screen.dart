import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/constants/app_router.dart';
import 'package:mail_forge/core/theme/providers/theme_provider.dart';
import 'package:mail_forge/core/utils/app_dialogs.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

/// Settings screen for accounts, sync/notifications, offline cache, and appearance.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <EmailAccount>[];
    final syncOverview = ref.watch(syncOverviewProvider);
    final syncNotifier = ref.read(syncOverviewProvider.notifier);
    final theme = Theme.of(context);

    return AppScaffold(
      title: 'Settings',
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'Accounts', subtitle: 'Manage configured mail accounts and server profiles.'),
                  const SizedBox(height: AppLayout.spacingMd),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_add_outlined),
                    title: const Text('Add Email Account', style: TextStyle(fontSize: 14)),
                    subtitle: const Text('Manual IMAP, POP3, and SMTP setup', style: TextStyle(fontSize: 11)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).pushNamed(AppRoutes.addAccount),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppLayout.spacingMd),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'Appearance', subtitle: 'Light theme is active; dark theme support is ready.'),
                  const SizedBox(height: AppLayout.spacingMd),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment<ThemeMode>(value: ThemeMode.light, label: Text('Light'), icon: Icon(Icons.light_mode_outlined)),
                      ButtonSegment<ThemeMode>(value: ThemeMode.dark, label: Text('Dark'), icon: Icon(Icons.dark_mode_outlined)),
                      ButtonSegment<ThemeMode>(value: ThemeMode.system, label: Text('System'), icon: Icon(Icons.brightness_auto_outlined)),
                    ],
                    selected: {themeMode},
                    style: ButtonStyle(iconSize: WidgetStatePropertyAll(16), textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12))),
                    onSelectionChanged: (selection) {
                      ref.read(themeModeProvider.notifier).setThemeMode(selection.first);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppLayout.spacingMd),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SectionHeader(title: 'Sync & Notifications', subtitle: 'Per-account sync intervals, IMAP IDLE, and offline cache.'),
                  const SizedBox(height: AppLayout.spacingSm),
                  for (final account in accounts) ...[
                    _AccountSyncSettingsTile(
                      account: account,
                      settings: syncOverview.settingsByAccount[account.id] ?? AccountSyncSettings(accountId: account.id),
                      onChanged: (updated) async {
                        if (updated.enableNotifications) {
                          await syncNotifier.requestNotificationPermission();
                        }
                        await syncNotifier.updateAccountSettings(updated);
                      },
                    ),
                    const Divider(height: AppLayout.spacingMd),
                  ],
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storage_outlined),
                    title: const Text('Offline Message Cache'),
                    subtitle: Text('${syncOverview.cachedBodyCount} message bodies cached locally'),
                    trailing: TextButton(
                      onPressed: syncOverview.cachedBodyCount == 0
                          ? null
                          : () async {
                              final confirmed = await AppDialogs.showConfirmation(
                                context,
                                title: 'Clear Offline Cache',
                                message: 'Remove locally cached email bodies? Your account list and server emails will not be deleted.',
                                confirmLabel: 'Clear',
                                isDestructive: true,
                              );
                              if (!confirmed) return;
                              await syncNotifier.clearOfflineCache();
                              if (context.mounted) {
                                AppSnackBar.showSuccess(context, message: 'Offline message cache cleared.');
                              }
                            },
                      child: const Text('Clear'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppLayout.spacingMd),
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: 'About MailForge'),
                  const SizedBox(height: AppLayout.spacingSm),
                  Text('Version 1.0.0 — Manual email client foundation.', style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountSyncSettingsTile extends StatelessWidget {
  const _AccountSyncSettingsTile({required this.account, required this.settings, required this.onChanged});

  final EmailAccount account;
  final AccountSyncSettings settings;
  final ValueChanged<AccountSyncSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(account.emailAddress, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: AppLayout.spacingXs),
        Row(
          children: [
            const Expanded(child: Text('Sync interval')),
            DropdownButton<int>(
              value: settings.syncIntervalMinutes,
              items: const [
                DropdownMenuItem(value: 5, child: Text('5 min')),
                DropdownMenuItem(value: 15, child: Text('15 min')),
                DropdownMenuItem(value: 30, child: Text('30 min')),
                DropdownMenuItem(value: 60, child: Text('60 min')),
              ],
              onChanged: (value) {
                if (value != null) {
                  onChanged(settings.copyWith(syncIntervalMinutes: value));
                }
              },
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('IMAP IDLE (foreground)', style: TextStyle(fontSize: 14)),
          value: settings.enableImapIdle,
          onChanged: (v) => onChanged(settings.copyWith(enableImapIdle: v)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Incoming email notifications', style: TextStyle(fontSize: 14)),
          value: settings.enableNotifications,
          onChanged: (v) => onChanged(settings.copyWith(enableNotifications: v)),
        ),
        if (settings.enableNotifications)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Show preview in notifications', style: TextStyle(fontSize: 14)),
            value: settings.showNotificationPreview,
            onChanged: (v) => onChanged(settings.copyWith(showNotificationPreview: v)),
          ),
      ],
    );
  }
}
