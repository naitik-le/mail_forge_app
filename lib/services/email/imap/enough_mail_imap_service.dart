import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:enough_mail/enough_mail.dart' as em;

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_filter.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Encapsulates `enough_mail` [em.ImapClient] operations behind MailForge models.
///
/// Protocol logging is disabled by default so credentials and auth tokens are
/// never emitted to logs.
class EnoughMailImapService {
  EnoughMailImapService();

  em.ImapClient? _client;
  EmailMailbox? _selectedMailbox;
  StreamSubscription<em.ImapEvent>? _idleSubscription;
  Timer? _idleKeepaliveTimer;
  StreamController<void>? _idleController;

  bool get isConnected => _client?.isConnected ?? false;

  Future<bool> supportsIdle() async {
    final client = _client;
    if (client == null || !client.isConnected) return false;
    return client.serverInfo.supportsIdle;
  }

  Stream<void> startIdle({EmailMailbox? mailbox}) {
    final controller = StreamController<void>.broadcast();
    _idleController?.close();
    _idleController = controller;

    () async {
      try {
        final client = _requireConnectedClient();
        if (!client.serverInfo.supportsIdle) {
          throw const ProtocolFailure(message: 'IMAP IDLE is not supported by this server.', isRetryable: false);
        }

        if (mailbox != null) {
          await selectMailbox(mailbox);
        } else if (_selectedMailbox == null) {
          final inbox = await client.selectInbox();
          _selectedMailbox = _mapMailbox(inbox);
        }

        await _idleSubscription?.cancel();
        _idleSubscription = client.eventBus.on<em.ImapEvent>().listen(
          (event) {
            if (event is em.ImapMessagesExistEvent ||
                event is em.ImapMessagesRecentEvent ||
                event is em.ImapFetchEvent ||
                event is em.ImapExpungeEvent ||
                event is em.ImapVanishedEvent) {
              if (!controller.isClosed) {
                controller.add(null);
              }
            } else if (event is em.ImapConnectionLostEvent) {
              if (!controller.isClosed) {
                controller.addError(const ConnectionFailure(message: 'IMAP IDLE connection lost.'));
              }
            }
          },
          onError: (Object err, StackTrace st) {
            if (!controller.isClosed) {
              controller.addError(err, st);
            }
          },
        );

        await client.idleStart();
        AppLogger.info('IMAP', 'Started IMAP IDLE on ${_selectedMailbox?.name ?? 'INBOX'}');

        _idleKeepaliveTimer?.cancel();
        _idleKeepaliveTimer = Timer.periodic(const Duration(minutes: 14), (_) async {
          final activeClient = _client;
          if (activeClient == null || !activeClient.isConnected) return;
          try {
            await activeClient.idleDone();
            await activeClient.idleStart();
            AppLogger.debug('IMAP', 'Refreshed IMAP IDLE keepalive');
          } catch (e) {
            if (!controller.isClosed) {
              controller.addError(e);
            }
          }
        });
      } catch (e, st) {
        if (!controller.isClosed) {
          controller.addError(e, st);
        }
      }
    }();

    return controller.stream;
  }

  Future<void> stopIdle() async {
    _idleKeepaliveTimer?.cancel();
    _idleKeepaliveTimer = null;
    await _idleSubscription?.cancel();
    _idleSubscription = null;

    final client = _client;
    if (client != null && client.isConnected && client.isLoggedIn) {
      try {
        await client.idleDone();
      } catch (_) {
        // Ignore if not currently in IDLE state.
      }
    }

    final controller = _idleController;
    _idleController = null;
    if (controller != null && !controller.isClosed) {
      await controller.close();
    }
  }

  Future<void> connectAndAuthenticate({required EmailAccount account, required AccountCredentials credentials}) async {
    final endpoint = account.incomingServer;
    ConnectionValidator.validateEndpoint(endpoint);

    if (endpoint.incomingProtocol != IncomingProtocol.imap) {
      throw const ValidationFailure(message: 'Incoming endpoint is not configured for IMAP.');
    }

    await disconnect();

    final client = em.ImapClient(
      isLogEnabled: false,
      onBadCertificate: endpoint.allowUntrustedCertificate ? (X509Certificate cert) => cert.endValidity.isAfter(DateTime.now()) : null,
    );
    try {
      AppLogger.info('IMAP', 'Connecting to ${endpoint.hostname}:${endpoint.port} (${endpoint.securityMode.name})');
      await client
          .connectToServer(endpoint.hostname, endpoint.port, isSecure: endpoint.securityMode == TlsSecurityMode.sslTls)
          .timeout(const Duration(seconds: 10));
      AppLogger.info('IMAP', 'TCP/TLS connected to ${endpoint.hostname}');

      if (endpoint.securityMode == TlsSecurityMode.startTls) {
        AppLogger.info('IMAP', 'Upgrading connection with STARTTLS');
        await client.startTls();
      }

      AppLogger.info('IMAP', 'Authenticating ${account.emailAddress} via ${credentials.authMethod.name}');
      switch (credentials) {
        case PasswordCredentials(:final password):
          await client.login(account.username, password);
        case OAuth2Credentials(:final accessToken):
          await client.authenticateWithOAuth2(account.username, accessToken);
      }

      AppLogger.info('IMAP', 'Authenticated ${account.emailAddress}');
      _client = client;
    } on HandshakeException catch (e) {
      AppLogger.error('IMAP', 'TLS handshake failed: ${e.message}', e);
      await _safeDisconnect(client);
      throw ConnectionFailure(
        message:
            'TLS certificate verification failed for ${endpoint.hostname}:${endpoint.port}. Enable "Trust unverified TLS certificate" if this server uses a self-signed or newer CA certificate.',
      );
    } on em.ImapException catch (e) {
      AppLogger.error('IMAP', 'IMAP exception: ${e.message ?? 'unknown'}', e);
      await _safeDisconnect(client);
      throw _mapImapException(e, account);
    } on EmailFailure catch (e) {
      AppLogger.error('IMAP', 'Failure: ${e.message}', e);
      await _safeDisconnect(client);
      rethrow;
    } catch (e) {
      AppLogger.error('IMAP', 'Connection failed to ${endpoint.hostname}:${endpoint.port}', e);
      await _safeDisconnect(client);
      throw ConnectionFailure(message: 'Could not connect to IMAP server ${endpoint.hostname}:${endpoint.port}.');
    }
  }

  Future<List<EmailMailbox>> listMailboxes() async {
    final client = _requireConnectedClient();
    try {
      AppLogger.info('IMAP', 'Listing mailboxes');
      final mailboxes = await client.listMailboxes();
      AppLogger.info('IMAP', 'Found ${mailboxes.length} mailboxes');
      return mailboxes.map(_mapMailbox).toList(growable: false);
    } on em.ImapException catch (e) {
      AppLogger.error('IMAP', 'listMailboxes failed: ${e.message ?? 'IMAP error'}', e);
      throw ProtocolFailure(message: 'Failed to list mailboxes: ${e.message ?? 'IMAP error'}', isRetryable: true);
    } catch (e) {
      AppLogger.error('IMAP', 'listMailboxes unexpected error: $e', e);
      rethrow;
    }
  }

  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async {
    final client = _requireConnectedClient();
    try {
      AppLogger.info('IMAP', 'Selecting mailbox "${mailbox.name}" (${mailbox.encodedPath})');
      final selected = await client.selectMailboxByPath(mailbox.encodedPath);
      final mapped = _mapMailbox(selected);
      _selectedMailbox = mapped;
      AppLogger.info('IMAP', 'Selected "${mapped.name}": ${mapped.totalCount} total, ${mapped.unreadCount} unread');
      return mapped;
    } on em.ImapException catch (e) {
      AppLogger.error('IMAP', 'selectMailbox failed: ${e.message ?? 'IMAP error'}', e);
      throw ProtocolFailure(message: 'Failed to select mailbox "${mailbox.name}": ${e.message ?? 'IMAP error'}', isRetryable: true);
    } catch (e) {
      AppLogger.error('IMAP', 'selectMailbox unexpected error: $e', e);
      rethrow;
    }
  }

  Future<List<EmailMessage>> fetchMessages({int page = 1, int pageSize = 25}) async {
    final client = _requireConnectedClient();
    if (_selectedMailbox == null) {
      AppLogger.info('IMAP', 'No mailbox selected; selecting INBOX');
      final inbox = await client.selectInbox();
      _selectedMailbox = _mapMailbox(inbox);
    }

    try {
      final total = _selectedMailbox?.totalCount ?? 0;
      AppLogger.info('IMAP', 'Fetching messages page=$page pageSize=$pageSize total=$total');
      if (total <= 0) {
        return const <EmailMessage>[];
      }

      final startOffset = (page - 1) * pageSize;
      if (startOffset >= total) {
        return const <EmailMessage>[];
      }

      final endSeq = total - startOffset;
      final startSeq = (endSeq - pageSize + 1).clamp(1, endSeq);
      final sequence = em.MessageSequence.fromRange(startSeq, endSeq);

      AppLogger.info('IMAP', 'Fetching sequence $startSeq:$endSeq');
      final result = await client.fetchMessages(sequence, '(UID FLAGS ENVELOPE BODY.PEEK[])');

      final messages = result.messages.map(_mapMimeMessage).toList(growable: false).reversed.toList(growable: false);
      AppLogger.info('IMAP', 'Fetched and parsed ${messages.length} messages');
      return messages;
    } on em.ImapException catch (e) {
      AppLogger.error('IMAP', 'fetchMessages IMAP error: ${e.message ?? 'IMAP error'}', e);
      throw ProtocolFailure(message: 'Failed to fetch messages: ${e.message ?? 'IMAP error'}', isRetryable: true);
    } catch (e) {
      AppLogger.error('IMAP', 'fetchMessages unexpected error: $e', e);
      rethrow;
    }
  }

  Future<void> updateMessageFlags({required int sequenceId, int? uid, bool? isRead, bool? isStarred}) async {
    final client = _requireConnectedClient();
    try {
      final sequence = uid != null ? em.MessageSequence.fromId(uid, isUid: true) : em.MessageSequence.fromId(sequenceId);

      Future<void> applyFlag(String flag, bool add) async {
        final action = add ? em.StoreAction.add : em.StoreAction.remove;
        if (uid != null) {
          await client.uidStore(sequence, [flag], action: action, silent: true);
        } else {
          await client.store(sequence, [flag], action: action, silent: true);
        }
      }

      if (isRead != null) {
        await applyFlag(em.MessageFlags.seen, isRead);
      }
      if (isStarred != null) {
        await applyFlag(em.MessageFlags.flagged, isStarred);
      }
    } on em.ImapException catch (e) {
      throw ProtocolFailure(message: 'Failed to update message flags: ${e.message ?? 'IMAP error'}', isRetryable: true);
    }
  }

  Future<void> updateMultipleMessageFlags({required List<int> sequenceIds, List<int>? uids, bool? isRead, bool? isStarred}) async {
    final client = _requireConnectedClient();
    final useUid = uids != null && uids.isNotEmpty;
    final ids = useUid ? uids : sequenceIds;
    if (ids.isEmpty) return;

    try {
      final sequence = em.MessageSequence.fromIds(ids, isUid: useUid);

      Future<void> applyFlag(String flag, bool add) async {
        final action = add ? em.StoreAction.add : em.StoreAction.remove;
        if (useUid) {
          await client.uidStore(sequence, [flag], action: action, silent: true);
        } else {
          await client.store(sequence, [flag], action: action, silent: true);
        }
      }

      if (isRead != null) {
        await applyFlag(em.MessageFlags.seen, isRead);
      }
      if (isStarred != null) {
        await applyFlag(em.MessageFlags.flagged, isStarred);
      }
    } on em.ImapException catch (e) {
      throw ProtocolFailure(message: 'Failed to update message flags: ${e.message ?? 'IMAP error'}', isRetryable: true);
    }
  }

  /// Builds an RFC 3501 IMAP SEARCH criteria string from [query].
  @visibleForTesting
  static String buildImapSearchCriteria(EmailSearchQuery query) {
    final tokens = <String>[];
    final filter = query.filter;

    switch (filter.readStatus) {
      case ReadStatusFilter.all:
        break;
      case ReadStatusFilter.unread:
        tokens.add('UNSEEN');
      case ReadStatusFilter.read:
        tokens.add('SEEN');
    }

    if (filter.starredOnly) {
      tokens.add('FLAGGED');
    }

    final from = filter.from?.trim();
    if (from != null && from.isNotEmpty) {
      tokens.add('FROM ${_quoteImapString(from)}');
    }

    final to = filter.to?.trim();
    if (to != null && to.isNotEmpty) {
      tokens.add('TO ${_quoteImapString(to)}');
    }

    if (filter.dateFrom != null) {
      tokens.add('SINCE ${_formatImapDate(filter.dateFrom!)}');
    }

    if (filter.dateTo != null) {
      // IMAP BEFORE is exclusive of the given date, so add 1 day to make dateTo inclusive.
      final exclusiveEnd = filter.dateTo!.add(const Duration(days: 1));
      tokens.add('BEFORE ${_formatImapDate(exclusiveEnd)}');
    }

    final text = query.text.trim();
    if (text.isNotEmpty) {
      tokens.add('TEXT ${_quoteImapString(text)}');
    }

    if (tokens.isEmpty) {
      return 'ALL';
    }
    return tokens.join(' ');
  }

  static String _quoteImapString(String raw) {
    final sanitized = raw.replaceAll('\r', ' ').replaceAll('\n', ' ').replaceAll('\\', r'\\').replaceAll('"', r'\"');
    return '"$sanitized"';
  }

  static String _formatImapDate(DateTime date) {
    const months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final local = date.toLocal();
    return '${local.day}-${months[local.month - 1]}-${local.year}';
  }

  Future<EmailSearchPage> searchMessages({required EmailSearchQuery query, EmailMailbox? mailbox}) async {
    final client = _requireConnectedClient();
    if (mailbox != null) {
      await selectMailbox(mailbox);
    } else if (_selectedMailbox == null) {
      final inbox = await client.selectInbox();
      _selectedMailbox = _mapMailbox(inbox);
    }

    final criteria = buildImapSearchCriteria(query);
    AppLogger.info('IMAP', 'Searching mailbox "${_selectedMailbox?.name ?? 'INBOX'}" page=${query.page}');

    try {
      em.SearchImapResult searchResult;
      var usedUidSearch = true;
      try {
        searchResult = await client.uidSearchMessages(searchCriteria: criteria);
      } on em.ImapException {
        usedUidSearch = false;
        searchResult = await client.searchMessages(searchCriteria: criteria);
      }

      final allIds = searchResult.matchingSequence?.toList() ?? <int>[];
      if (allIds.isEmpty) {
        return const EmailSearchPage(messages: <EmailMessage>[], totalCount: 0, hasMore: false);
      }

      // Newest first.
      final reversedIds = allIds.reversed.toList(growable: false);
      final totalCount = reversedIds.length;
      final start = (query.page - 1) * query.pageSize;
      if (start >= totalCount) {
        return EmailSearchPage(messages: const <EmailMessage>[], totalCount: totalCount, hasMore: false);
      }
      final end = (start + query.pageSize).clamp(0, totalCount);
      final pageIds = reversedIds.sublist(start, end);
      final sliceSequence = em.MessageSequence.fromIds(pageIds, isUid: usedUidSearch);

      final fetchResult = usedUidSearch
          ? await client.uidFetchMessages(sliceSequence, '(UID FLAGS ENVELOPE BODY.PEEK[])')
          : await client.fetchMessages(sliceSequence, '(UID FLAGS ENVELOPE BODY.PEEK[])');

      var messages = fetchResult.messages.map(_mapMimeMessage).toList(growable: false).reversed.toList(growable: false);

      String? capabilityNote;
      if (query.filter.hasAttachments) {
        messages = messages.where((m) => m.hasAttachments).toList(growable: false);
        capabilityNote = 'Attachment filter applied to fetched search results (IMAP has no universal attachment flag).';
      }

      return EmailSearchPage(messages: messages, totalCount: totalCount, hasMore: end < totalCount, capabilityNote: capabilityNote);
    } on em.ImapException catch (e) {
      AppLogger.error('IMAP', 'searchMessages failed: ${e.message ?? 'IMAP error'}', e);
      throw ProtocolFailure(message: 'Failed to search messages: ${e.message ?? 'IMAP error'}', isRetryable: true);
    }
  }

  Future<void> moveMessages({required List<int> sequenceIds, List<int>? uids, required String targetMailboxPath}) async {
    final client = _requireConnectedClient();
    final useUid = uids != null && uids.isNotEmpty;
    final ids = useUid ? uids : sequenceIds;
    if (ids.isEmpty) return;

    final sequence = em.MessageSequence.fromIds(ids, isUid: useUid);
    try {
      AppLogger.info('IMAP', 'Moving ${ids.length} message(s) to $targetMailboxPath');
      try {
        if (useUid) {
          await client.uidMove(sequence, targetMailboxPath: targetMailboxPath);
        } else {
          await client.move(sequence, targetMailboxPath: targetMailboxPath);
        }
      } on em.ImapException {
        // Fallback for servers without RFC 6851 MOVE capability: COPY + \Deleted + EXPUNGE.
        AppLogger.warning('IMAP', 'MOVE unsupported or failed; falling back to COPY + Deleted + EXPUNGE');
        if (useUid) {
          await client.uidCopy(sequence, targetMailboxPath: targetMailboxPath);
          await client.uidStore(sequence, [em.MessageFlags.deleted], action: em.StoreAction.add, silent: true);
        } else {
          await client.copy(sequence, targetMailboxPath: targetMailboxPath);
          await client.store(sequence, [em.MessageFlags.deleted], action: em.StoreAction.add, silent: true);
        }
        await client.expunge();
      }
    } on em.ImapException catch (e) {
      throw ProtocolFailure(message: 'Failed to move messages: ${e.message ?? 'IMAP error'}', isRetryable: true);
    }
  }

  Future<void> deleteMessages({required List<int> sequenceIds, List<int>? uids, bool permanent = false}) async {
    final client = _requireConnectedClient();
    final useUid = uids != null && uids.isNotEmpty;
    final ids = useUid ? uids : sequenceIds;
    if (ids.isEmpty) return;

    final sequence = em.MessageSequence.fromIds(ids, isUid: useUid);
    try {
      AppLogger.info('IMAP', 'Deleting ${ids.length} message(s) (permanent=$permanent)');
      if (useUid) {
        await client.uidStore(sequence, [em.MessageFlags.deleted], action: em.StoreAction.add, silent: true);
      } else {
        await client.store(sequence, [em.MessageFlags.deleted], action: em.StoreAction.add, silent: true);
      }
      if (permanent) {
        await client.expunge();
      }
    } on em.ImapException catch (e) {
      throw ProtocolFailure(message: 'Failed to delete messages: ${e.message ?? 'IMAP error'}', isRetryable: true);
    }
  }

  /// Appends a sent [em.MimeMessage] to [targetMailboxPath] with the `\Seen` flag.
  Future<void> appendSentMessage({required em.MimeMessage message, required String targetMailboxPath}) async {
    final client = _requireConnectedClient();
    AppLogger.info('IMAP', 'Appending sent message to "$targetMailboxPath"');
    await client.appendMessage(message, flags: const [em.MessageFlags.seen], targetMailboxPath: targetMailboxPath);
  }

  Future<void> disconnect() async {
    await stopIdle();
    final client = _client;
    _client = null;
    _selectedMailbox = null;
    if (client != null) {
      await _safeDisconnect(client);
    }
  }

  em.ImapClient _requireConnectedClient() {
    final client = _client;
    if (client == null || !client.isConnected) {
      throw const ConnectionFailure(message: 'IMAP client is not connected.');
    }
    return client;
  }

  Future<void> _safeDisconnect(em.ImapClient client) async {
    try {
      if (client.isLoggedIn) {
        await client.logout();
      } else if (client.isConnected) {
        await client.disconnect();
      }
    } catch (_) {
      // Ignore cleanup errors on disconnect.
    }
  }

  EmailFailure _mapImapException(em.ImapException e, EmailAccount account) {
    final lower = (e.message ?? '').toLowerCase();
    if (lower.contains('auth') || lower.contains('login') || lower.contains('credentials') || lower.contains('password')) {
      return AuthenticationFailure(
        message: 'Authentication failed for ${account.emailAddress}. Verify your username, password, or provider authentication requirements.',
        requiresOAuth2: account.providerInfo.supportsOAuth2,
        mayRequireAppPassword: account.providerInfo.supportsAppPasswords,
      );
    }
    return ProtocolFailure(message: 'IMAP protocol error: ${e.message ?? 'Unknown error'}', isRetryable: true);
  }

  EmailMailbox _mapMailbox(em.Mailbox mailbox) {
    final role = switch (mailbox) {
      _ when mailbox.isInbox => MailboxRole.inbox,
      _ when mailbox.isSent => MailboxRole.sent,
      _ when mailbox.isDrafts => MailboxRole.drafts,
      _ when mailbox.isArchive => MailboxRole.archive,
      _ when mailbox.isTrash => MailboxRole.trash,
      _ when mailbox.isJunk => MailboxRole.junk,
      _ when mailbox.flags.contains(em.MailboxFlag.all) => MailboxRole.allMail,
      _ => MailboxRole.other,
    };

    return EmailMailbox(
      name: mailbox.name,
      encodedPath: mailbox.encodedPath,
      role: role,
      unreadCount: mailbox.messagesUnseen,
      totalCount: mailbox.messagesExists,
      flags: mailbox.flags.map((f) => f.name).toList(growable: false),
      pathSeparator: mailbox.pathSeparator,
      hasChildren: mailbox.flags.contains(em.MailboxFlag.hasChildren),
      isSelectable: !mailbox.flags.contains(em.MailboxFlag.noSelect),
      uidValidity: mailbox.uidValidity,
    );
  }

  @visibleForTesting
  EmailMessage mapMimeMessage(em.MimeMessage mime) => _mapMimeMessage(mime);

  EmailMessage _mapMimeMessage(em.MimeMessage mime) {
    mime.parse();
    final attachments = _extractAttachments(mime);

    final rawMessageId = mime.decodeHeaderValue('message-id')?.trim();
    final rawInReplyTo = mime.decodeHeaderValue('in-reply-to')?.trim();
    final rawReferences = mime.decodeHeaderValue('references')?.trim();
    final references = (rawReferences != null && rawReferences.isNotEmpty)
        ? rawReferences.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList(growable: false)
        : const <String>[];

    return EmailMessage(
      sequenceId: mime.sequenceId ?? 0,
      uid: mime.uid,
      subject: mime.decodeSubject() ?? '',
      from: _mapAddresses(
        (mime.from?.isNotEmpty ?? false) ? mime.from : mime.envelope?.from,
      ),
      to: _mapAddresses(
        (mime.to?.isNotEmpty ?? false) ? mime.to : mime.envelope?.to,
      ),
      cc: _mapAddresses(
        (mime.cc?.isNotEmpty ?? false) ? mime.cc : mime.envelope?.cc,
      ),
      bcc: _mapAddresses(
        (mime.bcc?.isNotEmpty ?? false) ? mime.bcc : mime.envelope?.bcc,
      ),
      replyTo: _mapAddresses(
        (mime.replyTo?.isNotEmpty ?? false)
            ? mime.replyTo
            : mime.envelope?.replyTo,
      ),
      sentAt: mime.decodeDate() ?? mime.envelope?.date,
      isRead: mime.isSeen,
      isFlagged: mime.isFlagged,
      plainTextBody: mime.decodeTextPlainPart(),
      htmlBody: mime.decodeTextHtmlPart(),
      attachments: attachments,
      messageId: (rawMessageId != null && rawMessageId.isNotEmpty) ? rawMessageId : null,
      inReplyTo: (rawInReplyTo != null && rawInReplyTo.isNotEmpty) ? rawInReplyTo : null,
      references: references,
    );
  }

  List<EmailAttachmentMeta> _extractAttachments(em.MimeMessage mime) {
    final collected = <EmailAttachmentMeta>[];
    final seenKeys = <String>{};

    void addPart(
      em.MimePart part, {
      em.ContentInfo? info,
      String? fetchId,
    }) {
      final contentType = part.getHeaderContentType() ?? info?.contentType;
      final mediaType = contentType?.mediaType;
      if (mediaType != null && mediaType.top == em.MediaToptype.multipart) {
        return;
      }

      final dispositionHeader =
          part.getHeaderContentDisposition() ?? info?.contentDisposition;
      final disposition = dispositionHeader?.disposition;
      final rawFileName =
          part.decodeFileName()?.trim() ?? info?.fileName?.trim();
      final isExplicitAttachment =
          disposition == em.ContentDisposition.attachment;
      final isInline = disposition == em.ContentDisposition.inline;
      final isTextPart =
          mediaType == null ||
          mediaType.sub == em.MediaSubtype.textPlain ||
          mediaType.sub == em.MediaSubtype.textHtml;

      // Skip normal inline/body text parts unless explicitly attached with a filename.
      if (isTextPart && !isExplicitAttachment && (rawFileName == null || rawFileName.isEmpty)) {
        return;
      }

      final mimeType = mediaType?.text ?? 'application/octet-stream';
      final rawCid =
          (info?.cid ?? part.decodeHeaderValue('content-id'))?.trim();
      final normalizedCid = _normalizeContentId(rawCid);
      final isImage = mimeType.toLowerCase().startsWith('image/');

      // Only include non-attachment parts when they carry media/files, a CID, or a filename.
      if (!isExplicitAttachment &&
          !isInline &&
          !isImage &&
          (rawFileName == null || rawFileName.isEmpty) &&
          normalizedCid == null) {
        return;
      }

      final dedupKey = fetchId != null && fetchId.isNotEmpty
          ? 'id:$fetchId'
          : 'meta:${rawFileName ?? ''}|$mimeType|${normalizedCid ?? ''}';
      if (!seenKeys.add(dedupKey)) return;

      Uint8List? bytes;
      if (isImage) {
        try {
          final decoded = part.decodeContentBinary();
          if (decoded != null &&
              decoded.isNotEmpty &&
              decoded.length <= 4 * 1024 * 1024) {
            bytes = decoded;
          }
        } catch (_) {}
      }

      final resolvedName = (rawFileName != null && rawFileName.isNotEmpty)
          ? rawFileName
          : _defaultAttachmentFileName(mimeType, isInline: isInline);

      collected.add(
        EmailAttachmentMeta(
          fileName: resolvedName,
          mimeType: mimeType,
          sizeBytes: info?.size ?? bytes?.length,
          contentId: normalizedCid,
          isInline: isInline,
          bytes: bytes,
        ),
      );
    }

    void walkParts(em.MimePart part, String? prefix) {
      final children = part.parts;
      if (children == null || children.isEmpty) {
        addPart(part, fetchId: prefix);
        return;
      }
      for (var i = 0; i < children.length; i++) {
        final child = children[i];
        final childId = prefix == null || prefix.isEmpty
            ? '${i + 1}'
            : '$prefix.${i + 1}';
        walkParts(child, childId);
      }
    }

    walkParts(mime, null);

    // Fallback for IMAP BODYSTRUCTURE-backed messages without eagerly populated child MimeParts.
    for (final disp in const [
      em.ContentDisposition.attachment,
      em.ContentDisposition.inline,
    ]) {
      for (final info in mime.findContentInfo(disposition: disp)) {
        if (disp == em.ContentDisposition.inline && info.isText) continue;
        final part = info.fetchId.isEmpty ? mime : mime.getPart(info.fetchId);
        if (part != null) {
          addPart(part, info: info, fetchId: info.fetchId);
        } else {
          final mimeType =
              info.contentType?.mediaType.text ?? 'application/octet-stream';
          final cid = _normalizeContentId(info.cid);
          final dedupKey = info.fetchId.isNotEmpty
              ? 'id:${info.fetchId}'
              : 'meta:${info.fileName ?? ''}|$mimeType|${cid ?? ''}';
          if (seenKeys.add(dedupKey)) {
            collected.add(
              EmailAttachmentMeta(
                fileName:
                    info.fileName ??
                    _defaultAttachmentFileName(
                      mimeType,
                      isInline: disp == em.ContentDisposition.inline,
                    ),
                mimeType: mimeType,
                sizeBytes: info.size,
                contentId: cid,
                isInline: disp == em.ContentDisposition.inline,
              ),
            );
          }
        }
      }
    }

    return collected;
  }

  static String? _normalizeContentId(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final stripped = trimmed.replaceAll(RegExp(r'^<|>$'), '').trim();
    return stripped.isEmpty ? null : stripped;
  }

  static String _defaultAttachmentFileName(
    String mimeType, {
    required bool isInline,
  }) {
    final lower = mimeType.toLowerCase();
    if (lower.startsWith('image/')) {
      final subtype = lower.substring('image/'.length).split(';').first.trim();
      final ext = subtype == 'jpeg' ? 'jpg' : (subtype.isEmpty ? 'png' : subtype);
      return isInline ? 'inline-image.$ext' : 'image.$ext';
    }
    if (lower == 'application/pdf') return 'document.pdf';
    return 'attachment';
  }

  List<EmailParticipant> _mapAddresses(List<em.MailAddress>? addresses) {
    if (addresses == null || addresses.isEmpty) {
      return const <EmailParticipant>[];
    }
    return addresses.map((addr) => EmailParticipant(emailAddress: addr.email, displayName: addr.personalName)).toList(growable: false);
  }
}
