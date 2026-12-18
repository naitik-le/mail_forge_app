import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/app/app.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _InMemoryCredentialVault implements CredentialVault {
  final Map<String, AccountCredentials> _store = {};

  @override
  Future<void> deleteCredentials(String credentialKey) async =>
      _store.remove(credentialKey);

  @override
  Future<bool> hasCredentials(String credentialKey) async =>
      _store.containsKey(credentialKey);

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      _store[credentialKey];

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {
    _store[credentialKey] = credentials;
  }
}

void main() {
  ProviderScope buildTestApp() {
    return ProviderScope(
      overrides: [
        accountLocalDataSourceProvider.overrideWithValue(
          InMemoryAccountLocalDataSource(),
        ),
        mailCacheDataSourceProvider.overrideWithValue(
          InMemoryMailCacheDataSource(),
        ),
        credentialVaultProvider.overrideWithValue(_InMemoryCredentialVault()),
      ],
      child: const MailForgeApp(),
    );
  }

  testWidgets('Home screen renders branding, empty inbox, and actions', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    expect(find.textContaining('Mail'), findsOneWidget);
    expect(find.bySemanticsLabel('MailForge logo'), findsOneWidget);
    expect(find.text('Your inbox is empty'), findsOneWidget);
    expect(find.byIcon(Icons.person_add_alt_1_outlined), findsOneWidget);
    expect(find.byIcon(Icons.search), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.byIcon(Icons.account_circle_outlined), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);

    await tester.tap(find.text('Add Email Account'));
    await tester.pumpAndSettle();

    expect(find.text('Add Email Account'), findsOneWidget);
    expect(find.text('IMAP Hostname'), findsOneWidget);
    await tester.ensureVisible(find.text('SMTP Hostname'));
    expect(find.text('SMTP Hostname'), findsOneWidget);
  });

  testWidgets('Settings entry point opens Settings screen and toggles theme', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(buildTestApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.settings_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('About MailForge'), findsOneWidget);

    await tester.tap(find.text('Dark'));
    await tester.pump();

    expect(find.text('Dark'), findsOneWidget);
  });
}
