import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/setting/presentation/screens/settings_screen.dart';
import 'package:mail_forge/features/sync/data/datasources/offline_queue_datasource.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/features/sync/domain/entities/offline_queue_item.dart';
import 'package:mail_forge/features/sync/domain/entities/sync_conflict_record.dart';
import 'package:mail_forge/features/sync/domain/services/background_sync_engine.dart';
import 'package:mail_forge/features/sync/domain/services/offline_queue_processor.dart';
import 'package:mail_forge/features/sync/presentation/providers/sync_providers.dart';
import 'package:mail_forge/features/sync/presentation/widgets/sync_status_bar.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/notifications/notification_service.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

class _FakeVault implements CredentialVault {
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
  }) async => _store[credentialKey] = credentials;
}

class _Phase6FakeEngine implements EmailProtocolEngine {
  _Phase6FakeEngine({
    required this.messagesByAccount,
    this.idleSupportedByAccount = const {},
    this.idleControllersByAccount = const {},
    this.nextFailure,
    this.syncDelay = Duration.zero,
    this.onSyncConnect,
  });

  final Map<String, List<EmailMessage>> messagesByAccount;
  final Map<String, bool> idleSupportedByAccount;
  final Map<String, StreamController<void>> idleControllersByAccount;
  final EmailFailure? nextFailure;
  final Duration syncDelay;
  final void Function(String accountId)? onSyncConnect;

  String? _accountId;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.disconnected;

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    onSyncConnect?.call(account.id);
    _accountId = account.id;
  }

  @override
  Future<void> disconnect() async => _accountId = null;

  @override
  Future<bool> supportsIdle() async =>
      idleSupportedByAccount[_accountId] ?? false;

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) =>
      idleControllersByAccount[_accountId]?.stream ??
      const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

  @override
  Future<List<EmailMailbox>> listMailboxes() async => const [
        EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
      ];

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

  @override
  Future<List<EmailMessage>> fetchMessages({
    int page = 1,
    int pageSize = 25,
  }) async {
    if (syncDelay > Duration.zero) {
      await Future<void>.delayed(syncDelay);
    }
    return messagesByAccount[_accountId] ?? const <EmailMessage>[];
  }

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) async {
    if (nextFailure != null) throw nextFailure!;
  }

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) async {
    if (nextFailure != null) throw nextFailure!;
  }

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (nextFailure != null) throw nextFailure!;
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) async {
    if (nextFailure != null) throw nextFailure!;
  }

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) async => const EmailSearchPage(messages: [], totalCount: 0, hasMore: false);

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async =>
      null;

  @override
  Future<void> reconnect() async {}

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {}

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {}
}

EmailAccount _acc(String id, String email) => EmailAccount(
  id: id,
  emailAddress: email,
  displayName: id,
  username: email,
  incomingServer: const ServerEndpointConfig(
    hostname: 'imap.example.com',
    port: 993,
    securityMode: TlsSecurityMode.sslTls,
    isOutgoing: false,
    incomingProtocol: IncomingProtocol.imap,
  ),
  outgoingServer: const ServerEndpointConfig(
    hostname: 'smtp.example.com',
    port: 465,
    securityMode: TlsSecurityMode.sslTls,
    isOutgoing: true,
  ),
  authReference: EmailAuthReference(
    credentialKey: 'cred-$id',
    method: EmailAuthMethod.password,
  ),
);

CachedEmailMessage _cachedMsg(String accId, String key, {bool isRead = false}) =>
    CachedEmailMessage(
      accountId: accId,
      accountEmail: '$accId@example.com',
      accountDisplayName: accId,
      mailboxPath: 'INBOX',
      messageKey: key,
      sequenceId: 1,
      uid: 1,
      subject: 'Subject $key',
      senderName: 'Alice',
      senderEmail: 'alice@example.com',
      preview: 'Secret preview text',
      receivedAt: DateTime.utc(2026, 3, 1),
      isRead: isRead,
      isStarred: false,
      hasAttachments: false,
    );

void main() {
  group('Phase 6 Models & copyWith()', () {
    test('AccountSyncState, OfflineQueueItem, CachedEmailBody clear nullable fields', () {
      final syncState = AccountSyncState(
        accountId: 'a1',
        lastSyncedAt: DateTime.utc(2026, 3, 1),
        errorMessage: 'Err',
      );
      final clearedSync = syncState.copyWith(
        clearLastSyncedAt: true,
        clearError: true,
        pendingOperationCount: 2,
        isUsingIdle: true,
      );
      expect(clearedSync.lastSyncedAt, isNull);
      expect(clearedSync.errorMessage, isNull);
      expect(clearedSync.pendingOperationCount, 2);
      expect(clearedSync.isUsingIdle, isTrue);

      final item = OfflineQueueItem(
        id: 'op1',
        accountId: 'a1',
        mailboxPath: 'INBOX',
        messageKey: 'uid:1',
        sequenceId: 1,
        action: const EmailBulkAction(type: EmailBulkActionType.markRead),
        nextRetryAt: DateTime.utc(2026, 3, 1),
        createdAt: DateTime.utc(2026, 3, 1),
        updatedAt: DateTime.utc(2026, 3, 1),
        errorMessage: 'Temp',
        conflictNote: 'Conflict',
      );
      final clearedItem = item.copyWith(
        clearNextRetryAt: true,
        clearErrorMessage: true,
        clearConflictNote: true,
      );
      expect(clearedItem.nextRetryAt, isNull);
      expect(clearedItem.errorMessage, isNull);
      expect(clearedItem.conflictNote, isNull);

      final body = CachedEmailBody(
        accountId: 'a1',
        mailboxPath: 'INBOX',
        messageKey: 'uid:1',
        plainTextBody: 'Hello',
        htmlBody: '<p>Hello</p>',
        cachedAt: DateTime.utc(2026, 3, 1),
      );
      expect(body.hasBody, isTrue);
      final clearedBody = body.copyWith(
        clearPlainTextBody: true,
        clearHtmlBody: true,
      );
      expect(clearedBody.hasBody, isFalse);
    });
  });

  group('OfflineQueueDataSource & OfflineQueueProcessor', () {
    late _FakeVault vault;
    late InMemoryMailCacheDataSource cache;
    late InMemoryOfflineQueueDataSource queueDs;
    late EmailAccount acc1;

    setUp(() async {
      vault = _FakeVault();
      cache = InMemoryMailCacheDataSource();
      queueDs = InMemoryOfflineQueueDataSource();
      acc1 = _acc('acc1', 'one@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p1'),
      );
      await cache.upsertMessages(
        accountId: 'acc1',
        mailboxPath: 'INBOX',
        messages: [_cachedMsg('acc1', 'uid:1')],
      );
    });

    test('deduplicates identical pending operations and recovers stuck processing on restart', () async {
      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(messagesByAccount: const {}),
      );
      final processor = OfflineQueueProcessor(
        queueDataSource: queueDs,
        inboxRepository: repo,
        cacheDataSource: cache,
      );

      final msg = _cachedMsg('acc1', 'uid:1');
      final first = await processor.enqueueOperation(
        message: msg,
        action: const EmailBulkAction(type: EmailBulkActionType.markRead),
      );
      final duplicate = await processor.enqueueOperation(
        message: msg,
        action: const EmailBulkAction(type: EmailBulkActionType.markRead),
      );
      expect(duplicate.id, first.id);
      expect(await queueDs.readAll(), hasLength(1));

      await queueDs.updateItem(
        first.copyWith(status: OfflineOperationStatus.processing),
      );
      final recovered = await processor.recoverAfterRestart();
      expect(recovered, 1);
      expect((await queueDs.readAll()).first.status, OfflineOperationStatus.pending);
    });

    test('retries transient failures with exponential backoff and stops at maxRetries', () async {
      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(
          messagesByAccount: const {},
          nextFailure: const ProtocolFailure(
            message: 'Temporary server busy',
            isRetryable: true,
          ),
        ),
      );
      final processor = OfflineQueueProcessor(
        queueDataSource: queueDs,
        inboxRepository: repo,
        cacheDataSource: cache,
        maxRetries: 2,
        baseBackoff: const Duration(seconds: 10),
      );

      await processor.enqueueOperation(
        message: _cachedMsg('acc1', 'uid:1'),
        action: const EmailBulkAction(type: EmailBulkActionType.markRead),
      );

      final pass1 = await processor.processEligible(accounts: [acc1]);
      expect(pass1.retriedCount, 1);
      final afterPass1 = (await queueDs.readAll()).first;
      expect(afterPass1.status, OfflineOperationStatus.pending);
      expect(afterPass1.retryCount, 1);
      expect(afterPass1.nextRetryAt, isNotNull);

      final pass2 = await processor.processEligible(
        accounts: [acc1],
        now: afterPass1.nextRetryAt!.add(const Duration(seconds: 1)),
      );
      expect(pass2.failedCount, 1);
      expect((await queueDs.readAll()).first.status, OfflineOperationStatus.failed);
    });

    test('resolves conflicts: missing folder records conflict, deleted-on-server updates cache', () async {
      // 1) Missing target folder -> ValidationFailure -> conflict
      final repoMissingFolder = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(messagesByAccount: const {}),
      );
      final processor1 = OfflineQueueProcessor(
        queueDataSource: queueDs,
        inboxRepository: repoMissingFolder,
        cacheDataSource: cache,
      );
      await processor1.enqueueOperation(
        message: _cachedMsg('acc1', 'uid:1'),
        action: const EmailBulkAction(
          type: EmailBulkActionType.moveToFolder,
          targetMailboxPath: 'NonExistent',
        ),
      );
      final res1 = await processor1.processEligible(accounts: [acc1]);
      expect(res1.conflicts, hasLength(1));
      expect(res1.conflicts.first.strategy, ConflictResolutionStrategy.recordAndNotify);

      // 2) Message deleted remotely while flag op pending -> serverAuthoritative
      final queueDs2 = InMemoryOfflineQueueDataSource();
      final repoDeletedRemote = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(
          messagesByAccount: const {},
          nextFailure: const ProtocolFailure(message: 'Message not found on server'),
        ),
      );
      final processor2 = OfflineQueueProcessor(
        queueDataSource: queueDs2,
        inboxRepository: repoDeletedRemote,
        cacheDataSource: cache,
      );
      await processor2.enqueueOperation(
        message: _cachedMsg('acc1', 'uid:1'),
        action: const EmailBulkAction(type: EmailBulkActionType.star),
      );
      final res2 = await processor2.processEligible(accounts: [acc1]);
      expect(res2.conflicts, hasLength(1));
      expect(res2.conflicts.first.strategy, ConflictResolutionStrategy.serverAuthoritative);
      expect(await cache.readMessages(accountId: 'acc1', mailboxPath: 'INBOX'), isEmpty);
    });
  });

  group('BackgroundSyncEngine, NetworkChecker, Notifications & Offline Bodies', () {
    test('prevents overlapping syncs, isolates accounts, caches bodies, and deduplicates notifications', () async {
      final vault = _FakeVault();
      final cache = InMemoryMailCacheDataSource();
      final queueDs = InMemoryOfflineQueueDataSource();
      final notifications = InMemoryNotificationService(permissionGranted: true);
      final acc1 = _acc('acc1', 'one@example.com');
      final acc2 = _acc('acc2', 'two@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p1'),
      );
      await vault.storeCredentials(
        credentialKey: acc2.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'p2'),
      );

      // Seed initial message so subsequent sync detects new unread message
      await cache.upsertMessages(
        accountId: 'acc1',
        mailboxPath: 'INBOX',
        messages: [_cachedMsg('acc1', 'uid:1', isRead: true)],
      );

      final connectivityController =
          StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(connectivityController.close);

      final networkChecker = NetworkChecker(
        checkConnectivityFn: () async => [ConnectivityResult.wifi],
        connectivityStreamFn: () => connectivityController.stream,
        lookupFn: (_) async => [InternetAddress.loopbackIPv4],
      );

      var acc1Connects = 0;
      final idleController = StreamController<void>.broadcast();
      addTearDown(idleController.close);

      final repo = InboxRepositoryImpl(
        cacheDataSource: cache,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(
          syncDelay: const Duration(milliseconds: 30),
          idleSupportedByAccount: const {'acc1': true, 'acc2': false},
          idleControllersByAccount: {'acc1': idleController},
          onSyncConnect: (id) {
            if (id == 'acc1') acc1Connects++;
          },
          messagesByAccount: {
            'acc1': [
              EmailMessage(
                sequenceId: 2,
                uid: 2,
                subject: 'New Arrival',
                from: const [EmailParticipant(emailAddress: 'boss@example.com', displayName: 'Boss')],
                plainTextBody: 'Full offline body text',
                sentAt: DateTime.utc(2026, 3, 2),
              ),
            ],
            'acc2': const [],
          },
        ),
      );

      final processor = OfflineQueueProcessor(
        queueDataSource: queueDs,
        inboxRepository: repo,
        cacheDataSource: cache,
      );

      final syncEngine = BackgroundSyncEngine(
        inboxRepository: repo,
        queueProcessor: processor,
        notificationService: notifications,
        networkChecker: networkChecker,
        authSessionCoordinator: AuthSessionCoordinator(credentialVault: vault),
        engineFactory: () => _Phase6FakeEngine(
          idleSupportedByAccount: const {'acc1': true, 'acc2': false},
          idleControllersByAccount: {'acc1': idleController},
          messagesByAccount: const {},
        ),
      );
      addTearDown(syncEngine.dispose);

      await syncEngine.initialize([acc1, acc2]);
      expect(syncEngine.isAccountUsingIdle('acc1'), isTrue);
      expect(syncEngine.isAccountUsingIdle('acc2'), isFalse); // Periodic fallback

      // Concurrent syncAccount calls for acc1 should coalesce (only 1 sync runs)
      await Future.wait([
        syncEngine.syncAccount(acc1),
        syncEngine.syncAccount(acc1),
      ]);
      expect(acc1Connects, 1);

      // Offline body was cached and notification was sent once
      final cachedBody = await repo.readCachedBody(
        accountId: 'acc1',
        mailboxPath: 'INBOX',
        messageKey: 'uid:2',
      );
      expect(cachedBody?.hasBody, isTrue);
      expect(cachedBody?.plainTextBody, 'Full offline body text');
      expect(notifications.shownNotifications, hasLength(1));

      // Second sync does not duplicate notification
      await syncEngine.syncAccount(acc1);
      expect(notifications.shownNotifications, hasLength(1));

      // Clear offline cache
      await repo.clearOfflineBodies(accountId: 'acc1');
      expect(await repo.getCachedBodyCount(accountId: 'acc1'), 0);

      // Permission denied suppresses notifications
      notifications.permissionGranted = false;
      notifications.clearDeduplicationForAccount('acc1');
      await notifications.notifyNewMessages(
        account: acc1,
        settings: const AccountSyncSettings(accountId: 'acc1'),
        newMessages: [_cachedMsg('acc1', 'uid:3')],
      );
      expect(notifications.shownNotifications, hasLength(1));
    });
  });

  group('Phase 6 UI (SyncStatusBar & SettingsScreen)', () {
    testWidgets('SyncStatusBar displays offline & pending count and SettingsScreen renders sync controls', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SyncStatusBar(
              overview: const SyncOverviewState(
                isOnline: false,
                pendingCount: 3,
              ),
              syncStates: const {},
              isRefreshing: false,
              onSyncNow: () {},
            ),
          ),
        ),
      );
      expect(find.text('Offline • 3 pending'), findsOneWidget);

      final accountDs = InMemoryAccountLocalDataSource();
      await accountDs.upsert(_acc('acc1', 'one@example.com'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            offlineQueueDataSourceProvider.overrideWithValue(
              InMemoryOfflineQueueDataSource(),
            ),
            notificationServiceProvider.overrideWithValue(
              InMemoryNotificationService(),
            ),
            networkCheckerProvider.overrideWithValue(
              NetworkChecker(
                checkConnectivityFn: () async => [ConnectivityResult.wifi],
                connectivityStreamFn: () =>
                    const Stream<List<ConnectivityResult>>.empty(),
                lookupFn: (_) async => [InternetAddress.loopbackIPv4],
              ),
            ),
            emailEngineFactoryProvider.overrideWithValue(
              () => _Phase6FakeEngine(messagesByAccount: const {}),
            ),
          ],
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sync & Notifications'), findsOneWidget);
      expect(find.text('IMAP IDLE (foreground)'), findsOneWidget);
      expect(find.text('Offline Message Cache'), findsOneWidget);
    });
  });
}
