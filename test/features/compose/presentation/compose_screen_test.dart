import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _WidgetTestVault implements CredentialVault {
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
  testWidgets(
    'ComposeScreen renders, enters recipients, expands CC/BCC, and validates',
    (WidgetTester tester) async {
      final accountsDs = InMemoryAccountLocalDataSource();
      await accountsDs.upsert(
        const EmailAccount(
          id: 'acc-1',
          emailAddress: 'me@example.com',
          displayName: 'Me',
          username: 'me@example.com',
          incomingServer: ServerEndpointConfig(
            hostname: 'imap.example.com',
            port: 993,
            securityMode: TlsSecurityMode.sslTls,
            isOutgoing: false,
            incomingProtocol: IncomingProtocol.imap,
          ),
          outgoingServer: ServerEndpointConfig(
            hostname: 'smtp.example.com',
            port: 465,
            securityMode: TlsSecurityMode.sslTls,
            isOutgoing: true,
          ),
          authReference: EmailAuthReference(
            credentialKey: 'cred-1',
            method: EmailAuthMethod.password,
          ),
          isDefault: true,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountsDs),
          mailCacheDataSourceProvider.overrideWithValue(
            InMemoryMailCacheDataSource(),
          ),
          draftLocalDataSourceProvider.overrideWithValue(
            InMemoryDraftLocalDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(_WidgetTestVault()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            home: const ComposeScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Compose'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
      expect(find.text('To'), findsOneWidget);

      // Tapping Send with no recipients shows validation error
      await tester.tap(find.text('Send'));
      await tester.pump();
      expect(
        find.text('Add at least one recipient in To, CC, or BCC.'),
        findsOneWidget,
      );

      // Expand CC / BCC
      await tester.tap(find.text('CC / BCC'));
      await tester.pump();
      expect(find.text('CC'), findsOneWidget);
      expect(find.text('BCC'), findsOneWidget);

      // Add recipient via comma
      await tester.enterText(
        find.byType(TextField).first,
        'alice@example.com,',
      );
      await tester.pump();
      expect(find.text('alice@example.com'), findsOneWidget);

      // Add attachment via notifier and verify attachment tile + removal
      container
          .read(composeNotifierProvider.notifier)
          .addAttachments(
            const [
              EmailAttachment(
                id: 'att-1',
                fileName: 'notes.pdf',
                mimeType: 'application/pdf',
                sizeBytes: 1536,
                filePath: '/tmp/notes.pdf',
              ),
            ],
            providerId: 'custom',
            checkFileExists: false,
          );
      await tester.pump();
      expect(find.text('notes.pdf'), findsOneWidget);
      expect(find.text('application/pdf • 1.5 KB'), findsOneWidget);

      // Allow debounced autosave timer to complete cleanly before teardown.
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
    },
  );
}
