import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';

/// Minimal logo placeholder widget for MailForge branding.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 32, this.showTitle = false});

  final double size;
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final mark = Semantics(
      label: 'MailForge logo',
      container: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(AppLayout.radiusSm),
          border: Border.all(color: colorScheme.primary.withValues(alpha: 0.2)),
        ),
        child: Icon(Icons.mail_outline_rounded, size: size * 0.58, color: colorScheme.primary),
      ),
    );

    if (!showTitle) {
      return mark;
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: AppLayout.spacingSm),
        Text('Mail Forge', style: theme.textTheme.titleLarge),
      ],
    );
  }
}
