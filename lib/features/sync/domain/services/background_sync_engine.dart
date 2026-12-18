import 'dart:async';

import 'package:flutter/widgets.dart';

import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/repositories/inbox_repository.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/services/offline_queue_processor.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/notifications/notification_service.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

/// Coordinates per-account periodic sync, foreground IMAP IDLE (with automatic
/// periodic fallback), connectivity-aware queue flushing, and new-mail alerts.
class BackgroundSyncEngine {
  BackgroundSyncEngine({
    required InboxRepository inboxRepository,
    required OfflineQueueProcessor queueProcessor,
    required NotificationService notificationService,
    required NetworkChecker networkChecker,
    required AuthSessionCoordinator authSessionCoordinator,
    required EmailEngineFactory engineFactory,
    this.onAccountSynced,
  }) : _inboxRepository = inboxRepository,
       _queueProcessor = queueProcessor,
       _notificationService = notificationService,
       _networkChecker = networkChecker,
       _authSessionCoordinator = authSessionCoordinator,
       _engineFactory = engineFactory;

  final InboxRepository _inboxRepository;
  final OfflineQueueProcessor _queueProcessor;
  final NotificationService _notificationService;
  final NetworkChecker _networkChecker;
  final AuthSessionCoordinator _authSessionCoordinator;
  final EmailEngineFactory _engineFactory;
  final void Function(String accountId)? onAccountSynced;

  final Map<String, Timer> _periodicTimers = <String, Timer>{};
  final Map<String, EmailProtocolEngine> _idleEngines =
      <String, EmailProtocolEngine>{};
  final Map<String, StreamSubscription<void>> _idleSubscriptions =
      <String, StreamSubscription<void>>{};
  final Set<String> _activeSyncAccountIds = <String>{};
  final Set<String> _cancelledAccountIds = <String>{};
  final Map<String, bool> _idleCapabilityCache = <String, bool>{};

  StreamSubscription<bool>? _connectivitySub;
  List<EmailAccount> _accounts = const <EmailAccount>[];
  AppLifecycleState _lifecycleState = AppLifecycleState.resumed;
  bool _isDisposed = false;

  bool isAccountSyncing(String accountId) =>
      _activeSyncAccountIds.contains(accountId);

  bool isAccountUsingIdle(String accountId) =>
      _idleEngines.containsKey(accountId);

  /// Initializes queue recovery after restart and listens for connectivity transitions.
  Future<void> initialize(List<EmailAccount> accounts) async {
    if (_isDisposed) return;
    await _queueProcessor.recoverAfterRestart();
    await _notificationService.initialize();

    _connectivitySub ??= _networkChecker.onConnectivityChanged.listen((
      isOnline,
    ) async {
      if (_isDisposed) return;
      if (isOnline) {
        AppLogger.info('SYNC_ENGINE', 'Network restored; flushing queue & syncing');
        await _queueProcessor.processEligible(accounts: _accounts);
        await syncAllAccounts(_accounts);
      } else {
        AppLogger.info('SYNC_ENGINE', 'Network lost; stopping IDLE sessions');
        await _stopAllIdle();
      }
    });

    await configureAccounts(accounts);
  }

  /// Updates the active account schedules and IDLE listeners cleanly.
  Future<void> configureAccounts(List<EmailAccount> accounts) async {
    if (_isDisposed) return;
    _accounts = List<EmailAccount>.unmodifiable(accounts);

    final activeIds = accounts.map((a) => a.id).toSet();
    for (final existingId in _periodicTimers.keys.toList()) {
      if (!activeIds.contains(existingId)) {
        await cancelAccountSync(existingId);
      }
    }

    for (final account in accounts) {
      final settings = await _inboxRepository.getSyncSettings(account.id);
      _schedulePeriodicForAccount(account, settings);
      if (_lifecycleState == AppLifecycleState.resumed &&
          settings.enableImapIdle) {
        await _startIdleForAccount(account, settings);
      } else {
        await _stopIdleForAccount(account.id);
      }
    }
  }

  /// Handles app lifecycle transitions: IDLE only runs while foregrounded.
  Future<void> handleLifecycleChange(AppLifecycleState state) async {
    _lifecycleState = state;
    if (state == AppLifecycleState.resumed) {
      await _queueProcessor.processEligible(accounts: _accounts);
      for (final account in _accounts) {
        final settings = await _inboxRepository.getSyncSettings(account.id);
        if (settings.enableImapIdle) {
          await _startIdleForAccount(account, settings);
        }
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      await _stopAllIdle();
    }
  }

  void _schedulePeriodicForAccount(
    EmailAccount account,
    AccountSyncSettings settings,
  ) {
    _periodicTimers[account.id]?.cancel();
    final interval = Duration(
      minutes: settings.syncIntervalMinutes.clamp(1, 240),
    );
    _periodicTimers[account.id] = Timer.periodic(interval, (_) {
      syncAccount(account);
    });
  }

  Future<void> _startIdleForAccount(
    EmailAccount account,
    AccountSyncSettings settings,
  ) async {
    if (_isDisposed || _idleEngines.containsKey(account.id)) return;
    if (_idleCapabilityCache[account.id] == false) return;
    if (!await _networkChecker.hasNetworkConnection()) return;

    final engine = _engineFactory();
    try {
      final credentials = await _authSessionCoordinator.resolveValidCredentials(
        account,
      );
      await engine.connect(account: account, credentials: credentials);
      final supported = await engine.supportsIdle();
      _idleCapabilityCache[account.id] = supported;

      if (!supported) {
        AppLogger.info(
          'SYNC_ENGINE',
          'IDLE unsupported for ${account.emailAddress}; using periodic sync fallback',
        );
        await engine.disconnect();
        return;
      }

      _idleEngines[account.id] = engine;
      _idleSubscriptions[account.id] = engine.startIdle().listen(
        (_) => syncAccount(account),
        onError: (Object err) async {
          AppLogger.warning(
            'SYNC_ENGINE',
            'IDLE interrupted for ${account.emailAddress}: $err',
          );
          await _stopIdleForAccount(account.id);
        },
      );
    } catch (e) {
      AppLogger.warning(
        'SYNC_ENGINE',
        'Could not start IDLE for ${account.emailAddress}: $e',
      );
      await engine.disconnect();
    }
  }

  Future<void> _stopIdleForAccount(String accountId) async {
    await _idleSubscriptions.remove(accountId)?.cancel();
    final engine = _idleEngines.remove(accountId);
    if (engine != null) {
      await engine.stopIdle();
      await engine.disconnect();
    }
  }

  Future<void> _stopAllIdle() async {
    for (final accountId in _idleEngines.keys.toList()) {
      await _stopIdleForAccount(accountId);
    }
  }

  /// Cancels periodic timer and IDLE session for [accountId].
  Future<void> cancelAccountSync(String accountId) async {
    _cancelledAccountIds.add(accountId);
    _periodicTimers.remove(accountId)?.cancel();
    await _stopIdleForAccount(accountId);
  }

  /// Synchronizes all configured accounts independently without overlap.
  Future<void> syncAllAccounts(List<EmailAccount> accounts) async {
    await Future.wait(accounts.map(syncAccount));
  }

  /// Synchronizes a single [account] across its configured folders, flushes
  /// eligible queued operations, and notifies on newly arrived unread mail.
  Future<void> syncAccount(EmailAccount account) async {
    if (_isDisposed || _activeSyncAccountIds.contains(account.id)) return;
    _cancelledAccountIds.remove(account.id);
    _activeSyncAccountIds.add(account.id);

    try {
      if (!await _networkChecker.hasNetworkConnection()) {
        return;
      }

      await _queueProcessor.processEligible(
        accounts: [account],
        accountId: account.id,
      );

      if (_cancelledAccountIds.contains(account.id)) return;

      final settings = await _inboxRepository.getSyncSettings(account.id);
      for (final folderPath in settings.syncedMailboxPaths) {
        if (_cancelledAccountIds.contains(account.id)) break;

        final before = await _inboxRepository.getCachedMessages(
          accountId: account.id,
          accounts: [account],
          mailboxPath: folderPath,
        );
        final knownKeys = before.map((m) => m.globalUniqueKey).toSet();

        final result = await _inboxRepository.syncAccount(
          account: account,
          mailboxPath: folderPath,
        );

        final syncState = result.syncStates[account.id];
        if (syncState?.status == AccountSyncStatus.success &&
            knownKeys.isNotEmpty) {
          final newlyArrived = result.messages
              .where(
                (m) => !knownKeys.contains(m.globalUniqueKey) && !m.isRead,
              )
              .toList(growable: false);
          if (newlyArrived.isNotEmpty) {
            await _notificationService.notifyNewMessages(
              account: account,
              settings: settings,
              newMessages: newlyArrived,
            );
          }
        }
      }

      onAccountSynced?.call(account.id);
    } finally {
      _activeSyncAccountIds.remove(account.id);
    }
  }

  Future<void> dispose() async {
    _isDisposed = true;
    for (final timer in _periodicTimers.values) {
      timer.cancel();
    }
    _periodicTimers.clear();
    await _stopAllIdle();
    await _connectivitySub?.cancel();
    _connectivitySub = null;
  }
}
