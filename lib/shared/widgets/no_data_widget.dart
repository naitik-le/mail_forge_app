import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';

import 'app_button.dart';

/// Centered empty-state placeholder with optional primary action.
class NoDataWidget extends StatelessWidget {
  const NoDataWidget({super.key, required this.icon, required this.title, required this.subtitle, this.actionLabel, this.actionIcon, this.onAction});

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingXl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(AppLayout.radiusLg),
            ),
            child: Icon(icon, size: 30, color: colorScheme.primary),
          ),
          const SizedBox(height: AppLayout.spacingLg),
          Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: AppLayout.spacingSm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Text(subtitle, style: theme.textTheme.bodyMedium, textAlign: TextAlign.center),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: AppLayout.spacingLg),
            AppButton(label: actionLabel!, icon: actionIcon, onPressed: onAction),
          ],
        ],
      ),
    );
  }
}
