import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/theme/app_colors.dart';

/// Centralized Material 3 theme configuration for MailForge.
abstract final class AppTheme {
  static ThemeData get light => _buildTheme(Brightness.light);

  static ThemeData get dark => _buildTheme(Brightness.dark);

  static ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;

    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: isDark ? AppColors.primaryDark : AppColors.primary,
      onPrimary: isDark ? AppColors.onPrimaryDark : AppColors.onPrimary,
      primaryContainer: isDark ? const Color(0xFF1E3A8A) : const Color(0xFFDBEAFE),
      onPrimaryContainer: isDark ? const Color(0xFFDBEAFE) : const Color(0xFF1E3A8A),
      secondary: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
      onSecondary: isDark ? AppColors.darkBackground : AppColors.lightSurface,
      secondaryContainer: isDark ? AppColors.darkSurfaceVariant : AppColors.lightSurfaceVariant,
      onSecondaryContainer: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
      error: isDark ? AppColors.errorDark : AppColors.errorLight,
      onError: isDark ? AppColors.darkBackground : AppColors.onPrimary,
      surface: isDark ? AppColors.darkSurface : AppColors.lightSurface,
      onSurface: isDark ? AppColors.darkTextPrimary : AppColors.lightTextPrimary,
      surfaceContainerHighest: isDark ? AppColors.darkSurfaceVariant : AppColors.lightSurfaceVariant,
      onSurfaceVariant: isDark ? AppColors.darkTextSecondary : AppColors.lightTextSecondary,
      outline: isDark ? AppColors.darkBorder : AppColors.lightBorder,
      outlineVariant: isDark ? AppColors.darkBorder : AppColors.lightBorder,
    );

    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final scaffoldBg = isDark ? AppColors.darkBackground : AppColors.lightBackground;
    final primaryColor = colorScheme.primary;

    final baseTextTheme = ThemeData(brightness: brightness).textTheme;
    final textTheme = baseTextTheme.copyWith(
      headlineSmall: baseTextTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.3, color: colorScheme.onSurface),
      titleLarge: baseTextTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.2, color: colorScheme.onSurface),
      titleMedium: baseTextTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: colorScheme.onSurface),
      titleSmall: baseTextTheme.titleSmall?.copyWith(fontWeight: FontWeight.w500, color: colorScheme.onSurface),
      bodyLarge: baseTextTheme.bodyLarge?.copyWith(color: colorScheme.onSurface, height: 1.45),
      bodyMedium: baseTextTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.45),
      bodySmall: baseTextTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.45),
      labelLarge: baseTextTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      labelMedium: baseTextTheme.labelMedium?.copyWith(fontWeight: FontWeight.w500),
      labelSmall: baseTextTheme.labelSmall?.copyWith(fontWeight: FontWeight.w400),
    );

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppLayout.radiusMd),
      borderSide: BorderSide(color: borderColor),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: scaffoldBg,
      textTheme: textTheme,
      iconTheme: IconThemeData(color: colorScheme.onSurfaceVariant, size: AppLayout.iconMd),
      primaryIconTheme: IconThemeData(color: colorScheme.primary, size: AppLayout.iconMd),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(iconSize: AppLayout.iconMd, minimumSize: const Size(40, 40)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scaffoldBg,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: IconThemeData(color: colorScheme.onSurface, size: AppLayout.iconLg),
        actionsIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant, size: AppLayout.iconLg),
        shape: Border(bottom: BorderSide(color: borderColor)),
      ),
      cardTheme: CardThemeData(
        color: colorScheme.surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppLayout.radiusLg),
          side: BorderSide(color: borderColor),
        ),
      ),
      dividerTheme: DividerThemeData(color: borderColor, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: isDark ? AppColors.darkSurfaceVariant.withValues(alpha: 0.45) : AppColors.lightSurface,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: 14),
        border: inputBorder,
        enabledBorder: inputBorder,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          borderSide: BorderSide(color: primaryColor, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          borderSide: BorderSide(color: colorScheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          borderSide: BorderSide(color: colorScheme.error, width: 1.5),
        ),
        labelStyle: textTheme.labelLarge?.copyWith(fontSize: 14, color: colorScheme.primary),
        hintStyle: textTheme.bodyMedium?.copyWith(fontSize: 14, color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          iconSize: AppLayout.iconSm,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingLg, vertical: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          iconSize: AppLayout.iconSm,
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingLg, vertical: 12),
          side: BorderSide(color: borderColor),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
          textStyle: textTheme.labelLarge,
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return colorScheme.onPrimary;
          }
          return colorScheme.onSurfaceVariant;
        }),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          iconSize: const WidgetStatePropertyAll(AppLayout.iconSm),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd))),
          side: WidgetStatePropertyAll(BorderSide(color: borderColor)),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingXs),
        horizontalTitleGap: AppLayout.spacingMd,
        minVerticalPadding: AppLayout.spacingSm,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppLayout.radiusMd)),
        iconColor: colorScheme.onSurfaceVariant,
        textColor: colorScheme.onSurface,
        selectedColor: primaryColor,
        selectedTileColor: primaryColor.withValues(alpha: isDark ? 0.14 : 0.08),
        titleTextStyle: textTheme.bodyLarge?.copyWith(fontSize: 14, fontWeight: FontWeight.w500, color: colorScheme.onSurface),
        subtitleTextStyle: textTheme.bodySmall?.copyWith(fontSize: 12, color: colorScheme.onSurfaceVariant),
        leadingAndTrailingTextStyle: textTheme.labelMedium?.copyWith(fontSize: 12, color: colorScheme.onSurfaceVariant),
      ),
    );
  }
}
