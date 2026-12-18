import 'package:flutter/material.dart';

import 'package:mail_forge/features/setting/presentation/screens/settings_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/account_details_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/accounts_management_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/add_account_screen.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/presentation/screens/inbox_home_screen.dart';

/// Named route paths used throughout MailForge.
abstract final class AppRoutes {
  static const String home = '/';
  static const String accounts = '/accounts';
  static const String addAccount = '/accounts/add';
  static const String accountDetails = '/accounts/details';
  static const String compose = '/compose';
  static const String settings = '/settings';
}

/// Centralized route generator and global navigator key for application navigation.
abstract final class AppRouter {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.home:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const InboxHomeScreen(),
        );
      case AppRoutes.accounts:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AccountsManagementScreen(),
        );
      case AppRoutes.addAccount:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const AddAccountScreen(),
        );
      case AppRoutes.accountDetails:
        final accountId = settings.arguments as String?;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => AccountDetailsScreen(accountId: accountId),
        );
      case AppRoutes.compose:
        final args = settings.arguments as ComposeScreenArgs?;
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) =>
              ComposeScreen(args: args ?? const ComposeScreenArgs()),
        );
      case AppRoutes.settings:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const SettingsScreen(),
        );
      default:
        return MaterialPageRoute<void>(
          settings: settings,
          builder: (_) => const InboxHomeScreen(),
        );
    }
  }
}
