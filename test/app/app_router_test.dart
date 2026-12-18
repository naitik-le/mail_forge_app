import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/accounts/presentation/screens/account_details_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/accounts_management_screen.dart';
import 'package:mail_forge/features/accounts/presentation/screens/add_account_screen.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/presentation/screens/email_search_screen.dart';
import 'package:mail_forge/features/inbox/presentation/screens/inbox_home_screen.dart';
import 'package:mail_forge/features/setting/presentation/screens/settings_screen.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _TestVault implements CredentialVault {
  @override
  Future<void> deleteCredentials(String credentialKey) async {}

  @override
  Future<bool> hasCredentials(String credentialKey) async => false;

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      null;

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {}
}

void main() {
  Widget wrapRoute(Route<dynamic> route, {Key? scopeKey}) {
    return ProviderScope(
      key: scopeKey,
      overrides: [
        accountLocalDataSourceProvider.overrideWithValue(
          InMemoryAccountLocalDataSource(),
        ),
        mailCacheDataSourceProvider.overrideWithValue(
          InMemoryMailCacheDataSource(),
        ),
        credentialVaultProvider.overrideWithValue(_TestVault()),
      ],
      child: MaterialApp(
        onGenerateInitialRoutes: (_) => [route],
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }

  group('AppRouter.onGenerateRoute', () {
    testWidgets('maps every named route to its expected screen', (
      tester,
    ) async {
      final routeExpectations = <(String, Object?, Type)>[
        (AppRoutes.home, null, InboxHomeScreen),
        (AppRoutes.accounts, null, AccountsManagementScreen),
        (AppRoutes.addAccount, null, AddAccountScreen),
        (AppRoutes.accountDetails, 'acc-42', AccountDetailsScreen),
        (
          AppRoutes.compose,
          const ComposeScreenArgs(mode: ComposeMode.forward),
          ComposeScreen,
        ),
        (AppRoutes.search, null, EmailSearchScreen),
        (AppRoutes.settings, null, SettingsScreen),
        ('/non-existent-route', null, InboxHomeScreen),
      ];

      for (final (name, args, screenType) in routeExpectations) {
        final route = AppRouter.onGenerateRoute(
          RouteSettings(name: name, arguments: args),
        );
        expect(route, isA<AppPageRoute<void>>());

        await tester.pumpWidget(wrapRoute(route, scopeKey: UniqueKey()));
        await tester.pumpAndSettle();
        expect(find.byType(screenType), findsOneWidget);
      }
    });

    testWidgets('passes ComposeScreenArgs and accountId arguments through', (
      tester,
    ) async {
      final detailsRoute = AppRouter.onGenerateRoute(
        const RouteSettings(
          name: AppRoutes.accountDetails,
          arguments: 'acc-99',
        ),
      );
      await tester.pumpWidget(
        wrapRoute(detailsRoute, scopeKey: UniqueKey()),
      );
      await tester.pumpAndSettle();
      final details = tester.widget<AccountDetailsScreen>(
        find.byType(AccountDetailsScreen),
      );
      expect(details.accountId, 'acc-99');

      final composeRoute = AppRouter.onGenerateRoute(
        const RouteSettings(
          name: AppRoutes.compose,
          arguments: ComposeScreenArgs(
            mode: ComposeMode.replyAll,
            initialAccountId: 'acc-99',
          ),
        ),
      );
      await tester.pumpWidget(
        wrapRoute(composeRoute, scopeKey: UniqueKey()),
      );
      await tester.pumpAndSettle();
      final compose = tester.widget<ComposeScreen>(find.byType(ComposeScreen));
      expect(compose.args.mode, ComposeMode.replyAll);
      expect(compose.args.initialAccountId, 'acc-99');
    });

    testWidgets('AppPageRoute respects disableAnimations setting', (
      tester,
    ) async {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      AppPageRoute<void>(
                        page: const Scaffold(body: Text('Next')),
                      ),
                    );
                  },
                  child: const Text('Go'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Next'), findsOneWidget);
    });
  });
}
