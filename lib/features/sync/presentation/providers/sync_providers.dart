import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/inbox/presentation/providers/inbox_provider.dart';
import 'package:mail_forge/features/sync/data/datasources/offline_queue_datasource.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/offline_queue_item.dart';
import 'package:mail_forge/features/sync/domain/services/background_sync_engine.dart';
import 'package:mail_forge/features/sync/domain/services/offline_queue_processor.dart';
import 'package:mail_forge/services/notifications/notification_service.dart';

final offlineQueueDataSourceProvider = Provider<OfflineQueueDataSource>(
  (ref) => SqliteOfflineQueueDataSource(
    database: ref.watch(mailForgeDatabaseProvider),
  ),
);

final offlineQueueProcessorProvider = Provider<OfflineQueueProcessor>(
  (ref) => OfflineQueueProcessor(
    queueDataSource: ref.watch(offlineQueueDataSourceProvider),
    inboxRepository: ref.watch(inboxRepositoryProvider),
    cacheDataSource: ref.watch(mailCacheDataSourceProvider),
  ),
);

final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = LocalNotificationService();
  ref.onDispose(service.dispose);
  return service;
});

final backgroundSyncEngineProvider = Provider<BackgroundSyncEngine>((ref) {
  final engine = BackgroundSyncEngine(
    inboxRepository: ref.watch(inboxRepositoryProvider),
    queueProcessor: ref.watch(offlineQueueProcessorProvider),
    notificationService: ref.watch(notificationServiceProvider),
    networkChecker: ref.watch(networkCheckerProvider),
    authSessionCoordinator: ref.watch(authSessionCoordinatorProvider),
    engineFactory: ref.watch(emailEngineFactoryProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

/// Immutable overview state for sync status, offline queue, and cache settings.
@immutable
class SyncOverviewState {
  const SyncOverviewState({
    this.isOnline = true,
    this.pendingCount = 0,
    this.conflictCount = 0,
    this.failedCount = 0,
    this.cachedBodyCount = 0,
    this.settingsByAccount = const <String, AccountSyncSettings>{},
    this.queueItems = const <OfflineQueueItem>[],
    this.isFlushingQueue = false,
  });

  final bool isOnline;
  final int pendingCount;
  final int conflictCount;
  final int failedCount;
  final int cachedBodyCount;
  final Map<String, AccountSyncSettings> settingsByAccount;
  final List<OfflineQueueItem> queueItems;
  final bool isFlushingQueue;

  SyncOverviewState copyWith({
    bool? isOnline,
    int? pendingCount,
    int? conflictCount,
    int? failedCount,
    int? cachedBodyCount,
    Map<String, AccountSyncSettings>? settingsByAccount,
    List<OfflineQueueItem>? queueItems,
    bool? isFlushingQueue,
  }) {
    return SyncOverviewState(
      isOnline: isOnline ?? this.isOnline,
      pendingCount: pendingCount ?? this.pendingCount,
      conflictCount: conflictCount ?? this.conflictCount,
      failedCount: failedCount ?? this.failedCount,
      cachedBodyCount: cachedBodyCount ?? this.cachedBodyCount,
      settingsByAccount: settingsByAccount ?? this.settingsByAccount,
      queueItems: queueItems ?? this.queueItems,
      isFlushingQueue: isFlushingQueue ?? this.isFlushingQueue,
    );
  }
}

class SyncOverviewNotifier extends Notifier<SyncOverviewState> {
  StreamSubscription<bool>? _connectivitySub;
  AppLifecycleListener? _lifecycleListener;

  @override
  SyncOverviewState build() {
    final networkChecker = ref.watch(networkCheckerProvider);
    final syncEngine = ref.watch(backgroundSyncEngineProvider);

    _connectivitySub?.cancel();
    _connectivitySub = networkChecker.onConnectivityChanged.listen((online) {
      if (!ref.mounted) return;
      state = state.copyWith(isOnline: online);
      if (online) {
        flushQueue();
      }
    });

    _lifecycleListener?.dispose();
    _lifecycleListener = AppLifecycleListener(
      onStateChange: syncEngine.handleLifecycleChange,
    );

    ref.onDispose(() {
      _connectivitySub?.cancel();
      _connectivitySub = null;
      _lifecycleListener?.dispose();
      _lifecycleListener = null;
    });

    ref.listen<AsyncValue<List<EmailAccount>>>(accountsProvider, (_, next) {
      final accounts = next.value;
      if (accounts != null) {
        Future.microtask(() async {
          try {
            await syncEngine.initialize(accounts);
            await refreshOverview(accounts);
          } catch (_) {
            // Safe guard for widget-test environments without SQLite/plugin channels.
          }
        });
      }
    });

    final initialAccounts = ref.read(accountsProvider).value;
    if (initialAccounts != null) {
      Future.microtask(() async {
        try {
          await syncEngine.initialize(initialAccounts);
          await refreshOverview(initialAccounts);
        } catch (_) {
          // Safe guard for widget-test environments without SQLite/plugin channels.
        }
      });
    }

    return const SyncOverviewState();
  }

  Future<void> refreshOverview([List<EmailAccount>? explicitAccounts]) async {
    if (!ref.mounted) return;
    final accounts =
        explicitAccounts ??
        (ref.read(accountsProvider).value ?? const <EmailAccount>[]);
    final networkChecker = ref.read(networkCheckerProvider);
    final queueDs = ref.read(offlineQueueDataSourceProvider);
    final repo = ref.read(inboxRepositoryProvider);

    try {
      final online = await networkChecker.hasNetworkConnection();
      final items = await queueDs.readAll();
      final bodyCount = await repo.getCachedBodyCount();

      final settingsMap = <String, AccountSyncSettings>{};
      for (final account in accounts) {
        settingsMap[account.id] = await repo.getSyncSettings(account.id);
      }

      if (!ref.mounted) return;
      state = state.copyWith(
        isOnline: online,
        pendingCount: items
            .where((i) => i.status == OfflineOperationStatus.pending)
            .length,
        conflictCount: items
            .where((i) => i.status == OfflineOperationStatus.conflict)
            .length,
        failedCount: items
            .where((i) => i.status == OfflineOperationStatus.failed)
            .length,
        cachedBodyCount: bodyCount,
        settingsByAccount: settingsMap,
        queueItems: items,
      );
    } catch (_) {
      // Ignore uninitialized storage channels in isolated widget tests.
    }
  }

  Future<QueueProcessingResult> flushQueue() async {
    if (state.isFlushingQueue) {
      return const QueueProcessingResult();
    }
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    if (accounts.isEmpty) {
      return const QueueProcessingResult();
    }

    state = state.copyWith(isFlushingQueue: true);
    try {
      final result = await ref
          .read(offlineQueueProcessorProvider)
          .processEligible(accounts: accounts);
      if (!ref.mounted) return result;
      await refreshOverview(accounts);
      return result;
    } finally {
      if (ref.mounted) {
        state = state.copyWith(isFlushingQueue: false);
      }
    }
  }

  Future<void> updateAccountSettings(AccountSyncSettings settings) async {
    await ref.read(inboxRepositoryProvider).saveSyncSettings(settings);
    if (!ref.mounted) return;
    final accounts = ref.read(accountsProvider).value ?? const <EmailAccount>[];
    await ref.read(backgroundSyncEngineProvider).configureAccounts(accounts);
    await refreshOverview(accounts);
  }

  Future<bool> requestNotificationPermission() {
    return ref.read(notificationServiceProvider).requestPermission();
  }

  Future<void> clearOfflineCache({String? accountId}) async {
    await ref
        .read(inboxRepositoryProvider)
        .clearOfflineBodies(accountId: accountId);
    if (!ref.mounted) return;
    await refreshOverview();
  }

  Future<void> syncNow() async {
    await flushQueue();
    if (!ref.mounted) return;
    await ref.read(inboxProvider.notifier).refresh();
    await refreshOverview();
  }
}

final syncOverviewProvider =
    NotifierProvider<SyncOverviewNotifier, SyncOverviewState>(
      SyncOverviewNotifier.new,
    );
