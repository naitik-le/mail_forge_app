import 'package:flutter/material.dart';

import 'package:mail_forge/core/theme/app_colors.dart';

/// Semantic types for [AppSnackBar] feedback messages.
enum AppSnackBarType { success, error, warning, info }

/// Visual styling resolved for an [AppSnackBarType].
@immutable
class AppSnackBarStyle {
  const AppSnackBarStyle({
    required this.backgroundColor,
    required this.foregroundColor,
    required this.icon,
  });

  final Color backgroundColor;
  final Color foregroundColor;
  final IconData icon;
}

/// Resolves theme-aware colors and icons for each [AppSnackBarType].
extension AppSnackBarTypeStyle on AppSnackBarType {
  AppSnackBarStyle resolveStyle(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return switch (this) {
      AppSnackBarType.success => const AppSnackBarStyle(
        backgroundColor: AppColors.success,
        foregroundColor: Colors.white,
        icon: Icons.check_circle_outline,
      ),
      AppSnackBarType.error => AppSnackBarStyle(
        backgroundColor: colorScheme.error,
        foregroundColor: colorScheme.onError,
        icon: Icons.error_outline,
      ),
      AppSnackBarType.warning => const AppSnackBarStyle(
        backgroundColor: AppColors.warning,
        foregroundColor: Colors.white,
        icon: Icons.warning_amber_rounded,
      ),
      AppSnackBarType.info => AppSnackBarStyle(
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        icon: Icons.info_outline,
      ),
    };
  }
}
