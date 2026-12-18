import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/constants/app_constants.dart';
import 'package:mail_forge/core/theme/providers/theme_provider.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/shared/widgets/no_network_overlay.dart';

/// Root application widget configuring centralized theming, routing, and Riverpod.
class MailForgeApp extends ConsumerWidget {
  const MailForgeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      navigatorKey: AppRouter.navigatorKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      initialRoute: AppRoutes.home,
      onGenerateRoute: AppRouter.onGenerateRoute,
      builder: (context, child) {
        return NoNetworkOverlay(child: child ?? const SizedBox.shrink());
      },
    );
  }
}
