import 'dart:convert';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/domain/entities/account_sync_state.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_result.dart';
import 'package:mail_forge/features/inbox/domain/entities/mailbox_role_config.dart';
import 'package:mail_forge/features/inbox/domain/repositories/inbox_repository.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

typedef EmailEngineFactory = EmailProtocolEngine Function();

/// Coordinates IMAP synchronization, local caching, Unified Inbox aggregation,
/// and duplicate concurrent-sync prevention.
class InboxRepositoryImpl implements InboxRepository {
  InboxRepositoryImpl({
    required MailCacheDataSource cacheDataSource,
    required AuthSessionCoordinator authSessionCoordinator,
    required EmailEngineFactory engineFactory,
  }) : _cacheDataSource = cacheDataSource,
       _authSessionCoordinator = authSessionCoordinator,
       _engineFactory = engineFactory;

  final MailCacheDataSource _cacheDataSource;
  final AuthSessionCoordinator _authSessionCoordinator;
  final EmailEngineFactory _engineFactory;

  final Map<String, Future<InboxSyncResult>> _inFlightAccountSyncs = {};
  final Set<String> _inFlightBulkOperations = <String>{};

  @override
  Future<List<CachedEmailMessage>> getCachedMessages({
    String? accountId,
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
  }) async {
    if (accountId != null) {
      final mailboxes = await _cacheDataSource.readMailboxes(accountId);
      return _readFolderScopeMessages(
        accountId: accountId,
        mailboxes: mailboxes,
        activeMailboxPath: mailboxPath,
      );
    }
    final results = <CachedEmailMessage>[];
    for (final account in accounts) {
      final mailboxes = await _cacheDataSource.readMailboxes(account.id);
      results.addAll(
        await _readFolderScopeMessages(
          accountId: account.id,
          mailboxes: mailboxes,
          activeMailboxPath: mailboxPath,
        ),
      );
    }
    return results;
  }

  Future<List<CachedEmailMessage>> _readFolderScopeMessages({
    required String accountId,
    required List<EmailMailbox> mailboxes,
    required String activeMailboxPath,
  }) async {
    final activeRole = MailboxRoleConfig.inferFromPath(activeMailboxPath);
    if (activeRole != MailboxRole.inbox) {
      return _cacheDataSource.readMessages(
        accountId: accountId,
        mailboxPath: activeMailboxPath,
      );
    }

    // Gmail-style thread scope: Inbox + Sent + Archive for the same account,
    // strictly excluding Trash and Spam.
    final scopePaths = <String>{activeMailboxPath};
    for (final mb in mailboxes) {
      if (mb.role == MailboxRole.inbox ||
          mb.role == MailboxRole.sent ||
          mb.role == MailboxRole.archive) {
        scopePaths.add(mb.encodedPath);
      }
    }

    final merged = <String, CachedEmailMessage>{};
    for (final path in scopePaths) {
      final msgs = await _cacheDataSource.readMessages(
        accountId: accountId,
        mailboxPath: path,
      );
      for (final m in msgs) {
        merged[m.globalUniqueKey] = m;
      }
    }
    return merged.values.toList(growable: false);
  }

  @override
  Future<List<EmailMailbox>> getCachedMailboxes(String accountId) {
    return _cacheDataSource.readMailboxes(accountId);
  }

  @override
  Future<InboxSyncResult> syncAccount({
    required EmailAccount account,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  }) {
    final lockKey = '${account.id}::$mailboxPath::$page';
    final inFlight = _inFlightAccountSyncs[lockKey];
    if (inFlight != null) {
      return inFlight;
    }

    final future =
        _performAccountSync(
          account: account,
          mailboxPath: mailboxPath,
          page: page,
          pageSize: pageSize,
        ).whenComplete(() {
          _inFlightAccountSyncs.remove(lockKey);
        });

    _inFlightAccountSyncs[lockKey] = future;
    return future;
  }

  Future<InboxSyncResult> _performAccountSync({
    required EmailAccount account,
    required String mailboxPath,
    required int page,
    required int pageSize,
  }) async {
    await _cacheDataSource.saveSyncState(
      AccountSyncState(
        accountId: account.id,
        mailboxPath: mailboxPath,
        status: AccountSyncStatus.syncing,
        currentPage: page,
      ),
    );

    final engine = _engineFactory();
    try {
      final credentials = await _authSessionCoordinator.resolveValidCredentials(
        account,
      );

      await engine.connect(account: account, credentials: credentials);

      final mailboxes = await engine.listMailboxes();
      await _cacheDataSource.saveMailboxes(
        accountId: account.id,
        mailboxes: mailboxes,
      );

      final targetMailbox = mailboxes.cast<EmailMailbox?>().firstWhere(
        (m) =>
            m != null &&
            (m.encodedPath == mailboxPath ||
                (mailboxPath == 'INBOX' && m.role == MailboxRole.inbox)),
        orElse: () => null,
      );
      if (targetMailbox != null) {
        await engine.selectMailbox(targetMailbox);
      }

      final remoteMessages = await engine.fetchMessages(
        page: page,
        pageSize: pageSize,
      );

      final cachedMessages = remoteMessages
          .map(
            (msg) => _toCachedMessage(
              account: account,
              mailboxPath: mailboxPath,
              message: msg,
            ),
          )
          .toList(growable: false);

      await _cacheDataSource.upsertMessages(
        accountId: account.id,
        mailboxPath: mailboxPath,
        messages: cachedMessages,
      );

      final bodies = _buildBodiesToCache(
        accountId: account.id,
        mailboxPath: mailboxPath,
        remoteMessages: remoteMessages,
      );
      if (bodies.isNotEmpty) {
        await _cacheDataSource.saveMessageBodies(bodies);
      }

      final syncState = AccountSyncState(
        accountId: account.id,
        mailboxPath: mailboxPath,
        status: AccountSyncStatus.success,
        lastSyncedAt: DateTime.now().toUtc(),
        hasMore: remoteMessages.length >= pageSize,
        currentPage: page,
      );
      await _cacheDataSource.saveSyncState(syncState);

      final allCached = await _readFolderScopeMessages(
        accountId: account.id,
        mailboxes: mailboxes,
        activeMailboxPath: mailboxPath,
      );

      AppLogger.info(
        'INBOX',
        'Email list synced for ${account.emailAddress} ($mailboxPath, page=$page): fetched=${cachedMessages.length}, totalCached=${allCached.length}',
      );
      if (cachedMessages.isNotEmpty) {
        final bodyByKey = {for (final b in bodies) b.messageKey: b};
        final jsonMessages = cachedMessages
            .map((msg) {
              final body = bodyByKey[msg.messageKey];
              final parts = EmailBodyFormatter.parse(
                plainText:
                    (body?.plainTextBody != null &&
                        body!.plainTextBody!.trim().isNotEmpty)
                    ? body.plainTextBody
                    : msg.preview,
                html: body?.htmlBody,
              );
              return <String, Object?>{
                'accountId': msg.accountId,
                'accountEmail': msg.accountEmail,
                'accountDisplayName': msg.accountDisplayName,
                'mailboxPath': msg.mailboxPath,
                'messageKey': msg.messageKey,
                'sequenceId': msg.sequenceId,
                'uid': msg.uid,
                'subject': msg.subject,
                'senderName': msg.senderName,
                'senderEmail': msg.senderEmail,
                'recipientsText': msg.recipientsText,
                'receivedAt': msg.receivedAt?.toIso8601String(),
                'isRead': msg.isRead,
                'isStarred': msg.isStarred,
                'hasAttachments': msg.hasAttachments,
                'attachmentNamesText': msg.attachmentNamesText,
                'messageId': msg.messageId,
                'inReplyTo': msg.inReplyTo,
                'references': msg.references,
                'preview': msg.preview,
                'replyText': parts.mainBody,
                if (parts.quotedHeader != null &&
                    parts.quotedHeader!.isNotEmpty)
                  'quotedHeader': parts.quotedHeader,
                if (parts.quotedBody != null && parts.quotedBody!.isNotEmpty)
                  'quotedBody': parts.quotedBody,
              };
            })
            .toList(growable: false);

        AppLogger.debug(
          'INBOX',
          const JsonEncoder.withIndent('  ').convert(<String, Object?>{
            'account': account.emailAddress,
            'mailboxPath': mailboxPath,
            'page': page,
            'fetched': cachedMessages.length,
            'totalCached': allCached.length,
            'messages': jsonMessages,
          }),
        );
      }

      return InboxSyncResult(
        messages: allCached,
        syncStates: {account.id: syncState},
        mailboxes: mailboxes,
      );
    } on EmailFailure catch (e) {
      AppLogger.error(
        'SYNC',
        'Sync failed for ${account.emailAddress}: ${e.message}',
        e,
      );
      final isOffline = e is ConnectionFailure;
      final syncState = AccountSyncState(
        accountId: account.id,
        mailboxPath: mailboxPath,
        status: isOffline ? AccountSyncStatus.offline : AccountSyncStatus.error,
        errorMessage: e.message,
        currentPage: page,
      );
      await _cacheDataSource.saveSyncState(syncState);
      final cachedFallback = await _cacheDataSource.readMessages(
        accountId: account.id,
        mailboxPath: mailboxPath,
      );
      return InboxSyncResult(
        messages: cachedFallback,
        syncStates: {account.id: syncState},
      );
    } catch (e) {
      AppLogger.error(
        'SYNC',
        'Unexpected sync error for ${account.emailAddress}: $e',
        e,
      );
      final syncState = AccountSyncState(
        accountId: account.id,
        mailboxPath: mailboxPath,
        status: AccountSyncStatus.error,
        errorMessage: 'Unable to synchronize ${account.emailAddress}.',
        currentPage: page,
      );
      await _cacheDataSource.saveSyncState(syncState);
      final cachedFallback = await _cacheDataSource.readMessages(
        accountId: account.id,
        mailboxPath: mailboxPath,
      );
      return InboxSyncResult(
        messages: cachedFallback,
        syncStates: {account.id: syncState},
      );
    } finally {
      await engine.disconnect();
    }
  }

  @override
  Future<InboxSyncResult> syncUnifiedInbox({
    required List<EmailAccount> accounts,
    String mailboxPath = 'INBOX',
    int page = 1,
    int pageSize = 25,
  }) async {
    if (accounts.isEmpty) {
      return const InboxSyncResult(
        messages: <CachedEmailMessage>[],
        syncStates: <String, AccountSyncState>{},
      );
    }

    final results = await Future.wait(
      accounts.map(
        (account) => syncAccount(
          account: account,
          mailboxPath: mailboxPath,
          page: page,
          pageSize: pageSize,
        ),
      ),
    );

    final syncStates = <String, AccountSyncState>{};
    for (final result in results) {
      syncStates.addAll(result.syncStates);
    }

    final unified = await _cacheDataSource.readUnifiedMessages(
      accountIds: accounts.map((a) => a.id).toList(growable: false),
      mailboxPath: mailboxPath,
    );

    AppLogger.info(
      'INBOX',
      'Unified email list ($mailboxPath, page=$page): accounts=${accounts.length}, totalMessages=${unified.length}',
    );

    return InboxSyncResult(
      messages: unified,
      syncStates: syncStates,
      mailboxes: results.length == 1
          ? results.first.mailboxes
          : const <EmailMailbox>[],
    );
  }

  @override
  Future<CachedEmailMessage> updateMessageFlags({
    required EmailAccount account,
    required CachedEmailMessage message,
    bool? isRead,
    bool? isStarred,
  }) async {
    await _cacheDataSource.updateMessageFlags(
      accountId: message.accountId,
      mailboxPath: message.mailboxPath,
      messageKey: message.messageKey,
      isRead: isRead,
      isStarred: isStarred,
    );

    final updated = message.copyWith(isRead: isRead, isStarred: isStarred);

    final engine = _engineFactory();
    try {
      final credentials = await _authSessionCoordinator.resolveValidCredentials(
        account,
      );
      await engine.connect(account: account, credentials: credentials);
      await engine.updateMessageFlags(
        sequenceId: message.sequenceId,
        uid: message.uid,
        isRead: isRead,
        isStarred: isStarred,
      );
    } catch (_) {
      // Keep local optimistic update even if offline or server rejects flags.
    } finally {
      await engine.disconnect();
    }

    return updated;
  }

  @override
  Future<void> clearAccountCache(String accountId) {
    return _cacheDataSource.clearAccountCache(accountId);
  }

  @override
  Future<CachedEmailBody?> readCachedBody({
    required String accountId,
    required String mailboxPath,
    required String messageKey,
  }) {
    return _cacheDataSource.readMessageBody(
      accountId: accountId,
      mailboxPath: mailboxPath,
      messageKey: messageKey,
    );
  }

  @override
  Future<void> clearOfflineBodies({String? accountId}) {
    return _cacheDataSource.clearMessageBodies(accountId: accountId);
  }

  @override
  Future<int> getCachedBodyCount({String? accountId}) {
    return _cacheDataSource.getCachedBodyCount(accountId: accountId);
  }

  @override
  Future<AccountSyncSettings> getSyncSettings(String accountId) {
    return _cacheDataSource.readSyncSettings(accountId);
  }

  @override
  Future<void> saveSyncSettings(AccountSyncSettings settings) {
    return _cacheDataSource.saveSyncSettings(settings);
  }

  @override
  Future<List<EmailMailbox>> refreshMailboxes(EmailAccount account) async {
    final engine = _engineFactory();
    try {
      final credentials = await _authSessionCoordinator.resolveValidCredentials(
        account,
      );
      await engine.connect(account: account, credentials: credentials);
      final mailboxes = await engine.listMailboxes();
      await _cacheDataSource.saveMailboxes(
        accountId: account.id,
        mailboxes: mailboxes,
      );
      return mailboxes;
    } finally {
      await engine.disconnect();
    }
  }

  @override
  EmailMailbox? resolveMailboxByRole(
    List<EmailMailbox> mailboxes,
    MailboxRole role,
  ) {
    final byAttribute = mailboxes.cast<EmailMailbox?>().firstWhere(
      (m) => m != null && m.role == role && m.isSelectable,
      orElse: () => null,
    );
    if (byAttribute != null) return byAttribute;

    final config = MailboxRoleConfig.of(role);
    for (final candidate in config.fallbackNames) {
      final match = mailboxes.cast<EmailMailbox?>().firstWhere(
        (m) =>
            m != null &&
            m.isSelectable &&
            (m.name.toLowerCase() == candidate ||
                m.encodedPath.toLowerCase() == candidate),
        orElse: () => null,
      );
      if (match != null) return match;
    }
    return null;
  }

  @override
  Future<EmailSearchResult> searchMessages({
    required EmailSearchQuery query,
    required List<EmailAccount> accounts,
  }) async {
    if (accounts.isEmpty) {
      return EmailSearchResult(
        messages: const <CachedEmailMessage>[],
        origin: SearchResultOrigin.localCache,
        totalCount: 0,
        hasMore: false,
        page: query.page,
      );
    }

    final filterAccountId = query.filter.accountId;
    final targetAccounts = filterAccountId != null
        ? accounts.where((a) => a.id == filterAccountId).toList(growable: false)
        : accounts;

    if (targetAccounts.isEmpty) {
      throw const ValidationFailure(
        message: 'Selected search account is no longer available.',
      );
    }

    if (query.source == SearchSource.localOnly) {
      return _searchLocalCache(query: query, accounts: targetAccounts);
    }

    final serverMessages = <String, CachedEmailMessage>{};
    var totalCount = 0;
    var hasMore = false;
    var hadConnectionFallback = false;
    String? capabilityNote;

    for (final account in targetAccounts) {
      final engine = _engineFactory();
      try {
        final credentials = await _authSessionCoordinator
            .resolveValidCredentials(account);
        await engine.connect(account: account, credentials: credentials);

        final mailboxes = await engine.listMailboxes();
        await _cacheDataSource.saveMailboxes(
          accountId: account.id,
          mailboxes: mailboxes,
        );

        final mailboxPath = query.filter.mailboxPath ?? 'INBOX';
        final targetMailbox = mailboxes.cast<EmailMailbox?>().firstWhere(
          (m) =>
              m != null &&
              (m.encodedPath == mailboxPath ||
                  (mailboxPath == 'INBOX' && m.role == MailboxRole.inbox)),
          orElse: () => null,
        );

        final pageResult = await engine.searchMessages(
          query: query,
          mailbox: targetMailbox,
        );

        totalCount += pageResult.totalCount;
        if (pageResult.hasMore) hasMore = true;
        capabilityNote ??= pageResult.capabilityNote;

        final resolvedMailboxPath = targetMailbox?.encodedPath ?? mailboxPath;
        final cached = pageResult.messages
            .map(
              (m) => _toCachedMessage(
                account: account,
                mailboxPath: resolvedMailboxPath,
                message: m,
              ),
            )
            .toList(growable: false);

        final bodies = _buildBodiesToCache(
          accountId: account.id,
          mailboxPath: resolvedMailboxPath,
          remoteMessages: pageResult.messages,
        );
        if (bodies.isNotEmpty) {
          final mergedBodies = <CachedEmailBody>[];
          for (final body in bodies) {
            final existing = await _cacheDataSource.readMessageBody(
              accountId: body.accountId,
              mailboxPath: body.mailboxPath,
              messageKey: body.messageKey,
            );
            if (existing == null) {
              mergedBodies.add(body);
              continue;
            }
            final mergedPlain =
                (existing.plainTextBody?.trim().isNotEmpty ?? false)
                    ? existing.plainTextBody
                    : body.plainTextBody;
            final mergedHtml = (existing.htmlBody?.trim().isNotEmpty ?? false)
                ? existing.htmlBody
                : body.htmlBody;
            final mergedAttachments = existing.attachments.isNotEmpty
                ? existing.attachments
                : body.attachments;
            if (mergedPlain != existing.plainTextBody ||
                mergedHtml != existing.htmlBody ||
                mergedAttachments != existing.attachments) {
              mergedBodies.add(
                CachedEmailBody(
                  accountId: body.accountId,
                  mailboxPath: body.mailboxPath,
                  messageKey: body.messageKey,
                  plainTextBody: mergedPlain,
                  htmlBody: mergedHtml,
                  attachments: mergedAttachments,
                  cachedAt: body.cachedAt,
                ),
              );
            }
          }
          if (mergedBodies.isNotEmpty) {
            await _cacheDataSource.saveMessageBodies(mergedBodies);
          }
        }

        for (final item in cached) {
          serverMessages[item.globalUniqueKey] = item;
        }
      } on ConnectionFailure catch (e) {
        AppLogger.warning(
          'SEARCH',
          'Server search offline for ${account.emailAddress}: ${e.message}',
        );
        if (query.source == SearchSource.serverOnly) rethrow;
        hadConnectionFallback = true;
      } finally {
        await engine.disconnect();
      }
    }

    if (hadConnectionFallback && serverMessages.isEmpty) {
      final local = await _searchLocalCache(
        query: query,
        accounts: targetAccounts,
      );
      return local.copyWith(
        note: 'Offline: showing results from locally cached messages only.',
      );
    }

    final epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final sorted = serverMessages.values.toList(
      growable: false,
    )..sort((a, b) => (b.receivedAt ?? epoch).compareTo(a.receivedAt ?? epoch));

    return EmailSearchResult(
      messages: sorted,
      origin: hadConnectionFallback
          ? SearchResultOrigin.mixed
          : SearchResultOrigin.server,
      totalCount: totalCount,
      hasMore: hasMore,
      page: query.page,
      note: hadConnectionFallback
          ? 'Some accounts were offline; partial server results shown.'
          : capabilityNote,
    );
  }

  Future<EmailSearchResult> _searchLocalCache({
    required EmailSearchQuery query,
    required List<EmailAccount> accounts,
  }) async {
    final allMatches = await _cacheDataSource.searchMessages(
      accountIds: accounts.map((a) => a.id).toList(growable: false),
      query: query,
    );
    final total = allMatches.length;
    final start = (query.page - 1) * query.pageSize;
    if (start >= total) {
      return EmailSearchResult(
        messages: const <CachedEmailMessage>[],
        origin: SearchResultOrigin.localCache,
        totalCount: total,
        hasMore: false,
        page: query.page,
      );
    }
    final end = (start + query.pageSize).clamp(0, total);
    return EmailSearchResult(
      messages: allMatches.sublist(start, end),
      origin: SearchResultOrigin.localCache,
      totalCount: total,
      hasMore: end < total,
      page: query.page,
    );
  }

  @override
  Future<EmailFolderOperationResult> executeBulkAction({
    required List<EmailAccount> accounts,
    required List<CachedEmailMessage> messages,
    required EmailBulkAction action,
  }) async {
    if (messages.isEmpty) {
      return const EmailFolderOperationResult(succeededCount: 0);
    }

    final accountMap = {for (final a in accounts) a.id: a};
    final opKey =
        '${action.type.name}::${action.targetMailboxPath ?? ''}::${messages.map((m) => m.globalUniqueKey).join(',')}';
    if (_inFlightBulkOperations.contains(opKey)) {
      throw const ValidationFailure(
        message: 'This operation is already in progress.',
      );
    }
    _inFlightBulkOperations.add(opKey);

    try {
      // Group messages by (accountId, mailboxPath) to preserve strict isolation.
      final grouped = <String, List<CachedEmailMessage>>{};
      for (final msg in messages) {
        if (!accountMap.containsKey(msg.accountId)) {
          throw ValidationFailure(
            message: 'Account validation failed for message ${msg.messageKey}.',
          );
        }
        final scope = '${msg.accountId}::${msg.mailboxPath}';
        grouped.putIfAbsent(scope, () => <CachedEmailMessage>[]).add(msg);
      }

      var succeeded = 0;
      String? resolvedTargetPath = action.targetMailboxPath;

      for (final entry in grouped.entries) {
        final scopeMessages = entry.value;
        final account = accountMap[scopeMessages.first.accountId]!;
        final sourceMailboxPath = scopeMessages.first.mailboxPath;

        final engine = _engineFactory();
        try {
          final credentials = await _authSessionCoordinator
              .resolveValidCredentials(account);
          await engine.connect(account: account, credentials: credentials);

          final mailboxes = await engine.listMailboxes();
          await _cacheDataSource.saveMailboxes(
            accountId: account.id,
            mailboxes: mailboxes,
          );

          final sourceMailbox = mailboxes.cast<EmailMailbox?>().firstWhere(
            (m) =>
                m != null &&
                (m.encodedPath == sourceMailboxPath ||
                    (sourceMailboxPath == 'INBOX' &&
                        m.role == MailboxRole.inbox)),
            orElse: () => null,
          );
          if (sourceMailbox != null) {
            await engine.selectMailbox(sourceMailbox);
          }

          final seqIds = scopeMessages
              .map((m) => m.sequenceId)
              .toList(growable: false);
          final uids = scopeMessages
              .where((m) => m.uid != null)
              .map((m) => m.uid!)
              .toList(growable: false);
          final useUids = uids.length == scopeMessages.length ? uids : null;
          final messageKeys = scopeMessages
              .map((m) => m.messageKey)
              .toList(growable: false);

          switch (action.type) {
            case EmailBulkActionType.markRead:
            case EmailBulkActionType.markUnread:
            case EmailBulkActionType.star:
            case EmailBulkActionType.unstar:
              final isRead = action.type == EmailBulkActionType.markRead
                  ? true
                  : (action.type == EmailBulkActionType.markUnread
                        ? false
                        : null);
              final isStarred = action.type == EmailBulkActionType.star
                  ? true
                  : (action.type == EmailBulkActionType.unstar ? false : null);
              await engine.updateMultipleMessageFlags(
                sequenceIds: seqIds,
                uids: useUids,
                isRead: isRead,
                isStarred: isStarred,
              );
              await _cacheDataSource.updateMultipleMessageFlags(
                accountId: account.id,
                mailboxPath: sourceMailboxPath,
                messageKeys: messageKeys,
                isRead: isRead,
                isStarred: isStarred,
              );
            case EmailBulkActionType.archive:
            case EmailBulkActionType.moveToTrash:
            case EmailBulkActionType.moveToSpam:
            case EmailBulkActionType.restoreFromTrash:
            case EmailBulkActionType.markNotSpam:
            case EmailBulkActionType.moveToFolder:
              final targetPath = _resolveTargetMailboxPath(
                action: action,
                mailboxes: mailboxes,
                accountEmail: account.emailAddress,
              );
              resolvedTargetPath = targetPath;
              await engine.moveMessages(
                sequenceIds: seqIds,
                uids: useUids,
                targetMailboxPath: targetPath,
              );
              await _cacheDataSource.moveMessages(
                accountId: account.id,
                sourceMailboxPath: sourceMailboxPath,
                targetMailboxPath: targetPath,
                messageKeys: messageKeys,
              );
            case EmailBulkActionType.deletePermanently:
              await engine.deleteMessages(
                sequenceIds: seqIds,
                uids: useUids,
                permanent: true,
              );
              await _cacheDataSource.deleteMessages(
                accountId: account.id,
                mailboxPath: sourceMailboxPath,
                messageKeys: messageKeys,
              );
          }

          // Refresh mailboxes so folder unread/total counts stay accurate.
          final updatedMailboxes = await engine.listMailboxes();
          await _cacheDataSource.saveMailboxes(
            accountId: account.id,
            mailboxes: updatedMailboxes,
          );
          succeeded += scopeMessages.length;
        } finally {
          await engine.disconnect();
        }
      }

      return EmailFolderOperationResult(
        succeededCount: succeeded,
        targetMailboxPath: resolvedTargetPath,
      );
    } finally {
      _inFlightBulkOperations.remove(opKey);
    }
  }

  String _resolveTargetMailboxPath({
    required EmailBulkAction action,
    required List<EmailMailbox> mailboxes,
    required String accountEmail,
  }) {
    if (action.type == EmailBulkActionType.moveToFolder) {
      final path = action.targetMailboxPath;
      if (path == null || path.isEmpty) {
        throw const ValidationFailure(
          message: 'Please select a destination folder.',
        );
      }
      final exists = mailboxes.any(
        (m) => m.encodedPath == path && m.isSelectable,
      );
      if (!exists) {
        throw ValidationFailure(
          message:
              'Destination folder "$path" is not available on $accountEmail.',
        );
      }
      return path;
    }

    final role =
        BulkActionConfig.of(action.type).targetRole ?? MailboxRole.inbox;
    final target = resolveMailboxByRole(mailboxes, role);
    if (target == null) {
      final label = MailboxRoleConfig.of(role).label;
      throw ValidationFailure(
        message: '$label folder is not available for $accountEmail.',
      );
    }
    return target.encodedPath;
  }

  CachedEmailMessage _toCachedMessage({
    required EmailAccount account,
    required String mailboxPath,
    required EmailMessage message,
  }) {
    final sender = message.from.isNotEmpty ? message.from.first : null;
    final rawEmail = sender?.emailAddress.trim();
    final senderEmail = (rawEmail != null && rawEmail.isNotEmpty)
        ? rawEmail
        : null;
    final rawName = sender?.displayName?.trim();
    final senderName = (rawName != null && rawName.isNotEmpty) ? rawName : null;

    final messageKey = message.uid != null
        ? 'uid:${message.uid}'
        : 'seq:${message.sequenceId}';

    final recipientsText = [
      ...message.to,
      ...message.cc,
    ].map((p) => '${p.displayName ?? ''} ${p.emailAddress}'.trim()).join(', ');

    final attachmentNamesText = message.attachments
        .map((a) => a.fileName)
        .join(', ');

    final role = MailboxRoleConfig.inferFromPath(mailboxPath);
    final isOwnerFolder =
        role == MailboxRole.sent || role == MailboxRole.drafts;
    final visibleBcc = isOwnerFolder
        ? message.bcc
        : message.bcc
              .where(
                (p) =>
                    p.emailAddress.toLowerCase() ==
                    account.emailAddress.toLowerCase(),
              )
              .toList(growable: false);

    return CachedEmailMessage(
      accountId: account.id,
      accountEmail: account.emailAddress,
      accountDisplayName: account.displayName,
      mailboxPath: mailboxPath,
      messageKey: messageKey,
      sequenceId: message.sequenceId,
      uid: message.uid,
      subject: message.subject.trim().isEmpty
          ? '(No Subject)'
          : message.subject.trim(),
      senderName: senderName,
      senderEmail: senderEmail,
      preview: _buildSafePreview(message),
      receivedAt: message.sentAt?.toUtc(),
      isRead: message.isRead,
      isStarred: message.isFlagged,
      hasAttachments: message.hasAttachments,
      recipientsText: recipientsText,
      attachmentNamesText: attachmentNamesText,
      messageId: message.messageId,
      inReplyTo: message.inReplyTo,
      references: message.references,
      to: message.to,
      cc: message.cc,
      bcc: visibleBcc,
      replyTo: message.replyTo,
    );
  }

  List<CachedEmailBody> _buildBodiesToCache({
    required String accountId,
    required String mailboxPath,
    required List<EmailMessage> remoteMessages,
  }) {
    final now = DateTime.now().toUtc();
    return remoteMessages
        .where(
          (msg) =>
              (msg.plainTextBody != null && msg.plainTextBody!.isNotEmpty) ||
              (msg.htmlBody != null && msg.htmlBody!.isNotEmpty) ||
              msg.attachments.isNotEmpty,
        )
        .map((msg) {
          final key = msg.uid != null
              ? 'uid:${msg.uid}'
              : 'seq:${msg.sequenceId}';
          return CachedEmailBody(
            accountId: accountId,
            mailboxPath: mailboxPath,
            messageKey: key,
            plainTextBody: msg.plainTextBody,
            htmlBody: msg.htmlBody,
            attachments: msg.attachments,
            cachedAt: now,
          );
        })
        .toList(growable: false);
  }

  /// Extracts a short, sanitized plain-text preview without executing HTML.
  String _buildSafePreview(EmailMessage message) {
    return EmailBodyFormatter.buildListPreview(
      plainText: message.plainTextBody,
      html: message.htmlBody,
    );
  }
}
