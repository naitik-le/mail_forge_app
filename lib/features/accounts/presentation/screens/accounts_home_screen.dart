import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_router.dart';
import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

/// Polished MailForge home screen with branding, empty inbox state,
/// Add Email Account action, and Settings entry point.
class AccountsHomeScreen extends ConsumerWidget {
  const AccountsHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AppScaffold(
      title: null,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _HomeHeaderBar(onSettingsPressed: () => Navigator.of(context).pushNamed(AppRoutes.settings)),
          const SizedBox(height: AppLayout.spacingLg),
          AppCard(
            child: NoDataWidget(
              icon: Icons.inbox_outlined,
              title: 'Your inbox is empty',
              subtitle: 'Add an email account manually using IMAP, POP3, and SMTP settings to start managing your mail.',
              actionLabel: 'Add Email Account',
              actionIcon: Icons.add_circle_outline,
              onAction: () => Navigator.of(context).pushNamed(AppRoutes.addAccount),
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingSm),
            onTap: () => Navigator.of(context).pushNamed(AppRoutes.settings),
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.settings_outlined, color: colorScheme.primary),
              title: Text('Settings', style: theme.textTheme.titleMedium),
              subtitle: Text('Appearance and account preferences', style: theme.textTheme.bodyMedium),
              trailing: Icon(Icons.chevron_right, color: colorScheme.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: AppLayout.spacingMd),
          Wrap(
            spacing: AppLayout.spacingSm,
            runSpacing: AppLayout.spacingSm,
            alignment: WrapAlignment.center,
            children: [
              _ProtocolBadge(label: 'IMAP', colorScheme: colorScheme, textTheme: theme.textTheme),
              _ProtocolBadge(label: 'POP3', colorScheme: colorScheme, textTheme: theme.textTheme),
              _ProtocolBadge(label: 'SMTP', colorScheme: colorScheme, textTheme: theme.textTheme),
              _ProtocolBadge(label: 'SSL / TLS', colorScheme: colorScheme, textTheme: theme.textTheme),
            ],
          ),
        ],
      ),
    );
  }
}

class _HomeHeaderBar extends StatelessWidget {
  const _HomeHeaderBar({required this.onSettingsPressed});

  final VoidCallback onSettingsPressed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const AppLogo(size: 36, showTitle: true),
        const Spacer(),
        IconButton(onPressed: onSettingsPressed, icon: const Icon(Icons.settings_outlined), tooltip: 'Settings'),
      ],
    );
  }
}

class _ProtocolBadge extends StatelessWidget {
  const _ProtocolBadge({required this.label, required this.colorScheme, required this.textTheme});

  final String label;
  final ColorScheme colorScheme;
  final TextTheme textTheme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.outline),
      ),
      child: Text(
        label,
        style: textTheme.labelMedium?.copyWith(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
      ),
    );
  }
}
