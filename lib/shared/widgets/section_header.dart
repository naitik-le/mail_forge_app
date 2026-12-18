import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';

/// Section header with a title, optional subtitle, and optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              if (subtitle != null) ...[const SizedBox(height: AppLayout.spacingXs), Text(subtitle!, style: theme.textTheme.bodySmall)],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: AppLayout.spacingMd), trailing!],
      ],
    );
  }
}
