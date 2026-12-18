import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/core/theme/providers/theme_provider.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/accounts/presentation/screens/add_account_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/sync/data/datasources/offline_queue_datasource.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/notifications/notification_service.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _Vault implements CredentialVault {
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

class _FakeEngine implements EmailProtocolEngine {
  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.disconnected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async =>
      null;

  @override
  Future<List<EmailMessage>> fetchMessages({
    int page = 1,
    int pageSize = 25,
  }) async => const [];

  @override
  Future<List<EmailMailbox>> listMailboxes() async => const [];

  @override
  Future<void> reconnect() async {}

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {}

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) => const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

  @override
  Future<bool> supportsIdle() async => false;

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) async {}

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {}

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async => const EmailSearchPage(messages: [], totalCount: 0, hasMore: false);

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {}

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {}

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

void main() {
  testWidgets(
    'SettingsScreen switches themes, updates sync settings, clears offline cache, and opens AddAccount',
    (tester) async {
      final accountDs = InMemoryAccountLocalDataSource();
      await accountDs.upsert(
        const EmailAccount(
          id: 'acc-1',
          emailAddress: 'qa@example.com',
          displayName: 'QA',
          username: 'qa@example.com',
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
        ),
      );

      final mailCacheDs = InMemoryMailCacheDataSource();
      await mailCacheDs.saveMessageBodies([
        CachedEmailBody(
          accountId: 'acc-1',
          mailboxPath: 'INBOX',
          messageKey: 'uid:1',
          plainTextBody: 'Cached body',
          cachedAt: DateTime.utc(2026, 12, 10),
        ),
      ]);
      final queueDs = InMemoryOfflineQueueDataSource();
      final notifications = InMemoryNotificationService();

      final container = ProviderContainer(
        overrides: [
          accountLocalDataSourceProvider.overrideWithValue(accountDs),
          mailCacheDataSourceProvider.overrideWithValue(mailCacheDs),
          offlineQueueDataSourceProvider.overrideWithValue(queueDs),
          notificationServiceProvider.overrideWithValue(notifications),
          credentialVaultProvider.overrideWithValue(_Vault()),
          networkCheckerProvider.overrideWithValue(
            NetworkChecker(
              checkConnectivityFn: () async => [ConnectivityResult.wifi],
              connectivityStreamFn: () =>
                  const Stream<List<ConnectivityResult>>.empty(),
              lookupFn: (_) async => [InternetAddress.loopbackIPv4],
            ),
          ),
          emailEngineFactoryProvider.overrideWithValue(() => _FakeEngine()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            darkTheme: AppTheme.dark,
            initialRoute: AppRoutes.settings,
            onGenerateRoute: AppRouter.onGenerateRoute,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Switch theme Light -> Dark -> System
      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(container.read(themeModeProvider), ThemeMode.dark);
      await tester.tap(find.text('System'));
      await tester.pump();
      expect(container.read(themeModeProvider), ThemeMode.system);

      // Update sync interval dropdown from 15 min -> 30 min
      await tester.ensureVisible(find.text('15 min'));
      await tester.tap(find.text('15 min'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 min').last);
      await tester.pumpAndSettle();
      expect(
        container.read(syncOverviewProvider).settingsByAccount['acc-1']?.syncIntervalMinutes,
        30,
      );

      // Toggle IMAP IDLE off and Notifications off (hides preview switch)
      await tester.ensureVisible(find.text('IMAP IDLE (foreground)'));
      await tester.tap(find.text('IMAP IDLE (foreground)'));
      await tester.pumpAndSettle();
      expect(
        container.read(syncOverviewProvider).settingsByAccount['acc-1']?.enableImapIdle,
        isFalse,
      );

      expect(find.text('Show preview in notifications'), findsOneWidget);
      await tester.tap(find.text('Incoming email notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Show preview in notifications'), findsNothing);

      // Offline cache shows 1 cached body; Cancel preserves it; Clear removes it
      expect(find.text('1 message bodies cached locally'), findsOneWidget);
      await tester.ensureVisible(find.text('Clear'));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(find.text('Clear Offline Cache'), findsOneWidget);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('1 message bodies cached locally'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear').last);
      await tester.pumpAndSettle();
      expect(find.text('0 message bodies cached locally'), findsOneWidget);
      expect(find.text('Offline message cache cleared.'), findsOneWidget);

      // Navigate to Add Email Account
      await tester.ensureVisible(find.text('Add Email Account'));
      await tester.tap(find.text('Add Email Account'));
      await tester.pumpAndSettle();
      expect(find.byType(AddAccountScreen), findsOneWidget);

      // Tear down widget tree & container before test ends so periodic sync timers cancel
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
    },
  );
}
