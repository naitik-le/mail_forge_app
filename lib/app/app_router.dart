import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_animations.dart';
import 'package:mail_forge/features/setting/presentation/screens/settings_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/account_details_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/accounts_management_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/add_account_screen.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/presentation/screens/email_search_screen.dart';
import 'package:mail_forge/features/inbox/presentation/screens/inbox_home_screen.dart';

/// Named route paths used throughout MailForge.
abstract final class AppRoutes {
  static const String home = '/';
  static const String accounts = '/accounts';
  static const String addAccount = '/accounts/add';
  static const String accountDetails = '/accounts/details';
  static const String compose = '/compose';
  static const String search = '/search';
  static const String settings = '/settings';
}

/// Centralized route generator and global navigator key for application navigation.
abstract final class AppRouter {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    switch (settings.name) {
      case AppRoutes.home:
        return _buildRoute(settings, const InboxHomeScreen());
      case AppRoutes.accounts:
        return _buildRoute(settings, const AccountsManagementScreen());
      case AppRoutes.addAccount:
        return _buildRoute(settings, const AddAccountScreen());
      case AppRoutes.accountDetails:
        final accountId = settings.arguments as String?;
        return _buildRoute(settings, AccountDetailsScreen(accountId: accountId));
      case AppRoutes.compose:
        final args = settings.arguments as ComposeScreenArgs?;
        return _buildRoute(
          settings,
          ComposeScreen(args: args ?? const ComposeScreenArgs()),
        );
      case AppRoutes.search:
        return _buildRoute(settings, const EmailSearchScreen());
      case AppRoutes.settings:
        return _buildRoute(settings, const SettingsScreen());
      default:
        return _buildRoute(settings, const InboxHomeScreen());
    }
  }

  static Route<void> _buildRoute(RouteSettings settings, Widget page) {
    return AppPageRoute<void>(settings: settings, page: page);
  }
}

/// Smooth fade + subtle slide page route that respects reduced-motion settings.
class AppPageRoute<T> extends PageRouteBuilder<T> {
  AppPageRoute({super.settings, required Widget page})
      : super(
          pageBuilder: (context, animation, secondaryAnimation) => page,
          transitionDuration: AppAnimations.pageTransition,
          reverseTransitionDuration: AppAnimations.normal,
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final disableAnimations =
                MediaQuery.maybeDisableAnimationsOf(context) ?? false;
            if (disableAnimations) {
              return child;
            }
            final curved = CurvedAnimation(
              parent: animation,
              curve: AppAnimations.emphasized,
              reverseCurve: Curves.easeIn,
            );
            final slide = Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(curved);
            return FadeTransition(
              opacity: curved,
              child: SlideTransition(position: slide, child: child),
            );
          },
        );
}
