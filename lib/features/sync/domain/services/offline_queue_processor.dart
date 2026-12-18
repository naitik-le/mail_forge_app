import 'dart:math';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/repositories/inbox_repository.dart';
import 'package:mail_forge/features/sync/data/datasources/offline_queue_datasource.dart';
import 'package:mail_forge/features/sync/domain/entities/offline_queue_item.dart';
import 'package:mail_forge/features/sync/domain/entities/sync_conflict_record.dart';

/// Summary of a queue processing pass.
class QueueProcessingResult {
  const QueueProcessingResult({
    this.completedCount = 0,
    this.retriedCount = 0,
    this.failedCount = 0,
    this.conflicts = const <SyncConflictRecord>[],
  });

  final int completedCount;
  final int retriedCount;
  final int failedCount;
  final List<SyncConflictRecord> conflicts;
}

/// Processes persisted offline operations with exponential backoff + jitter,
/// duplicate-execution prevention, and deterministic conflict resolution.
class OfflineQueueProcessor {
  OfflineQueueProcessor({
    required OfflineQueueDataSource queueDataSource,
    required InboxRepository inboxRepository,
    required MailCacheDataSource cacheDataSource,
    this.maxRetries = 5,
    this.baseBackoff = const Duration(seconds: 30),
    this.maxBackoff = const Duration(minutes: 15),
    Random? random,
  }) : _queueDataSource = queueDataSource,
       _inboxRepository = inboxRepository,
       _cacheDataSource = cacheDataSource,
       _random = random ?? Random();

  final OfflineQueueDataSource _queueDataSource;
  final InboxRepository _inboxRepository;
  final MailCacheDataSource _cacheDataSource;
  final int maxRetries;
  final Duration baseBackoff;
  final Duration maxBackoff;
  final Random _random;

  final Set<String> _processingAccounts = <String>{};

  /// Computes bounded exponential backoff with up to 5 seconds of jitter.
  Duration computeBackoff(int retryCount, {bool includeJitter = true}) {
    final exponent = retryCount.clamp(0, 10);
    final rawMs = baseBackoff.inMilliseconds * (1 << exponent);
    final cappedMs = min(rawMs, maxBackoff.inMilliseconds);
    final jitterMs = includeJitter ? _random.nextInt(5000) : 0;
    return Duration(milliseconds: cappedMs + jitterMs);
  }

  /// Recovers any operations left in `processing` state after an app crash/restart.
  Future<int> recoverAfterRestart() =>
      _queueDataSource.recoverStuckProcessing();

  /// Enqueues an operation for later execution when offline or after transient error.
  Future<OfflineQueueItem> enqueueOperation({
    required CachedEmailMessage message,
    required EmailBulkAction action,
  }) {
    final now = DateTime.now().toUtc();
    final id =
        '${now.microsecondsSinceEpoch}_${message.accountId}_${message.messageKey}_${action.type.name}';
    return _queueDataSource.enqueue(
      OfflineQueueItem(
        id: id,
        accountId: message.accountId,
        mailboxPath: message.mailboxPath,
        messageKey: message.messageKey,
        sequenceId: message.sequenceId,
        uid: message.uid,
        action: action,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  /// Processes all eligible pending operations for [accounts].
  Future<QueueProcessingResult> processEligible({
    required List<EmailAccount> accounts,
    String? accountId,
    DateTime? now,
  }) async {
    final referenceNow = (now ?? DateTime.now()).toUtc();
    final accountMap = {for (final a in accounts) a.id: a};
    final eligible = await _queueDataSource.readEligiblePending(
      now: referenceNow,
      accountId: accountId,
    );

    var completed = 0;
    var retried = 0;
    var failed = 0;
    final conflicts = <SyncConflictRecord>[];

    for (final item in eligible) {
      if (_processingAccounts.contains(item.accountId)) {
        continue;
      }
      _processingAccounts.add(item.accountId);

      try {
        final account = accountMap[item.accountId];
        if (account == null) {
          final conflict = SyncConflictRecord(
            operationId: item.id,
            accountId: item.accountId,
            messageKey: item.messageKey,
            reason: 'Account is no longer configured.',
            strategy: ConflictResolutionStrategy.recordAndNotify,
            occurredAt: referenceNow,
          );
          conflicts.add(conflict);
          await _queueDataSource.updateItem(
            item.copyWith(
              status: OfflineOperationStatus.conflict,
              conflictNote: conflict.reason,
              updatedAt: referenceNow,
            ),
          );
          failed++;
          continue;
        }

        await _queueDataSource.updateItem(
          item.copyWith(
            status: OfflineOperationStatus.processing,
            updatedAt: referenceNow,
          ),
        );

        final cached = await _cacheDataSource.readMessages(
          accountId: item.accountId,
          mailboxPath: item.mailboxPath,
        );
        final msg =
            cached.cast<CachedEmailMessage?>().firstWhere(
              (m) => m?.messageKey == item.messageKey,
              orElse: () => null,
            ) ??
            CachedEmailMessage(
              accountId: account.id,
              accountEmail: account.emailAddress,
              accountDisplayName: account.displayName,
              mailboxPath: item.mailboxPath,
              messageKey: item.messageKey,
              sequenceId: item.sequenceId,
              uid: item.uid,
              subject: '',
              senderName: '',
              senderEmail: '',
              preview: '',
              receivedAt: item.createdAt,
              isRead: false,
              isStarred: false,
              hasAttachments: false,
            );

        await _inboxRepository.executeBulkAction(
          accounts: [account],
          messages: [msg],
          action: item.action,
        );

        await _queueDataSource.updateItem(
          item.copyWith(
            status: OfflineOperationStatus.completed,
            clearErrorMessage: true,
            clearNextRetryAt: true,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        completed++;
      } on ValidationFailure catch (e) {
        // E.g. target folder no longer exists on server -> record conflict.
        final conflict = SyncConflictRecord(
          operationId: item.id,
          accountId: item.accountId,
          messageKey: item.messageKey,
          reason: e.message,
          strategy: ConflictResolutionStrategy.recordAndNotify,
          occurredAt: DateTime.now().toUtc(),
        );
        conflicts.add(conflict);
        await _queueDataSource.updateItem(
          item.copyWith(
            status: OfflineOperationStatus.conflict,
            conflictNote: e.message,
            errorMessage: e.message,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        failed++;
      } on AuthenticationFailure catch (e) {
        // Permanent auth failure until user re-authenticates.
        await _queueDataSource.updateItem(
          item.copyWith(
            status: OfflineOperationStatus.failed,
            errorMessage: e.message,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
        failed++;
      } on EmailFailure catch (e) {
        final lower = e.message.toLowerCase();
        final isMissingOnServer =
            lower.contains('not found') ||
            lower.contains('no such message') ||
            lower.contains('expunged');

        if (isMissingOnServer) {
          if (item.action.type == EmailBulkActionType.deletePermanently ||
              item.action.type == EmailBulkActionType.moveToTrash) {
            // Server already deleted the message -> treat as resolved.
            await _queueDataSource.updateItem(
              item.copyWith(
                status: OfflineOperationStatus.completed,
                updatedAt: DateTime.now().toUtc(),
              ),
            );
            completed++;
          } else {
            final conflict = SyncConflictRecord(
              operationId: item.id,
              accountId: item.accountId,
              messageKey: item.messageKey,
              reason:
                  'Message was removed on the server before this change could sync.',
              strategy: ConflictResolutionStrategy.serverAuthoritative,
              occurredAt: DateTime.now().toUtc(),
            );
            conflicts.add(conflict);
            await _cacheDataSource.deleteMessages(
              accountId: item.accountId,
              mailboxPath: item.mailboxPath,
              messageKeys: [item.messageKey],
            );
            await _queueDataSource.updateItem(
              item.copyWith(
                status: OfflineOperationStatus.conflict,
                conflictNote: conflict.reason,
                errorMessage: e.message,
                updatedAt: DateTime.now().toUtc(),
              ),
            );
            failed++;
          }
          continue;
        }

        // Transient failure -> retry with exponential backoff + jitter up to maxRetries.
        final nextRetryCount = item.retryCount + 1;
        if (nextRetryCount >= maxRetries || !e.isRetryable) {
          await _queueDataSource.updateItem(
            item.copyWith(
              status: OfflineOperationStatus.failed,
              retryCount: nextRetryCount,
              errorMessage: e.message,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          failed++;
        } else {
          final delay = computeBackoff(item.retryCount);
          await _queueDataSource.updateItem(
            item.copyWith(
              status: OfflineOperationStatus.pending,
              retryCount: nextRetryCount,
              nextRetryAt: DateTime.now().toUtc().add(delay),
              errorMessage: e.message,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          retried++;
        }
      } catch (e) {
        AppLogger.error('QUEUE', 'Unexpected queue execution error', e);
        final nextRetryCount = item.retryCount + 1;
        if (nextRetryCount >= maxRetries) {
          await _queueDataSource.updateItem(
            item.copyWith(
              status: OfflineOperationStatus.failed,
              retryCount: nextRetryCount,
              errorMessage: 'Operation failed after $maxRetries attempts.',
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          failed++;
        } else {
          final delay = computeBackoff(item.retryCount);
          await _queueDataSource.updateItem(
            item.copyWith(
              status: OfflineOperationStatus.pending,
              retryCount: nextRetryCount,
              nextRetryAt: DateTime.now().toUtc().add(delay),
              errorMessage: 'Temporary failure; scheduled for retry.',
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          retried++;
        }
      } finally {
        _processingAccounts.remove(item.accountId);
      }
    }

    return QueueProcessingResult(
      completedCount: completed,
      retriedCount: retried,
      failedCount: failed,
      conflicts: conflicts,
    );
  }
}
