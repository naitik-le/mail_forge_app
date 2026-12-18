import 'dart:async';

import 'package:enough_mail/enough_mail.dart' as em;

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/core/validation/connection_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/mailbox_role_config.dart';
import 'package:mail_forge/services/email/discover/enough_mail_discovery_service.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/imap/enough_mail_imap_service.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/email/smtp/enough_mail_smtp_service.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// MailForge-owned [EmailProtocolEngine] backed by `enough_mail` adapters.
class EnoughMailEngine implements EmailProtocolEngine {
  EnoughMailEngine({
    ProviderDiscoveryService? discoveryService,
    EnoughMailImapService? imapService,
    EnoughMailSmtpService? smtpService,
    NetworkChecker? networkChecker,
  }) : _discoveryService = discoveryService ?? EnoughMailDiscoveryService(),
       _imapService = imapService ?? EnoughMailImapService(),
       _smtpService = smtpService ?? const EnoughMailSmtpService(),
       _networkChecker = networkChecker ?? NetworkChecker();

  final ProviderDiscoveryService _discoveryService;
  final EnoughMailImapService _imapService;
  final EnoughMailSmtpService _smtpService;
  final NetworkChecker _networkChecker;

  final StreamController<EmailConnectionState> _stateController =
      StreamController<EmailConnectionState>.broadcast();

  EmailConnectionState _currentState = EmailConnectionState.disconnected;
  EmailAccount? _activeAccount;
  AccountCredentials? _activeCredentials;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      _stateController.stream;

  @override
  EmailConnectionState get currentState => _currentState;

  void _emitState(EmailConnectionState next) {
    _currentState = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  @override
  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress) async {
    await _networkChecker.ensureConnected();
    return _discoveryService.discover(emailAddress);
  }

  @override
  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    await _networkChecker.ensureConnected();
    ConnectionValidator.validateAccount(account);
    await _imapService.connectAndAuthenticate(
      account: account,
      credentials: credentials,
    );
    await _imapService.disconnect();

    await _smtpService.verifyConnection(
      account: account,
      credentials: credentials,
    );
  }

  @override
  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  }) async {
    await _networkChecker.ensureConnected();
    ConnectionValidator.validateAccount(account);
    _emitState(EmailConnectionState.connecting);
    try {
      await _imapService.connectAndAuthenticate(
        account: account,
        credentials: credentials,
      );
      _activeAccount = account;
      _activeCredentials = credentials;
      _emitState(EmailConnectionState.connected);
    } catch (e) {
      _emitState(EmailConnectionState.error);
      if (e is ConnectionFailure) {
        _networkChecker.invalidateCache();
        unawaited(_networkChecker.hasNetworkConnection(forceRefresh: true));
      }
      rethrow;
    }
  }

  @override
  Future<void> reconnect() async {
    await _networkChecker.ensureConnected();
    final account = _activeAccount;
    final credentials = _activeCredentials;
    if (account == null || credentials == null) {
      throw const ConnectionFailure(
        message: 'No active account session to reconnect.',
      );
    }
    _emitState(EmailConnectionState.reconnecting);
    try {
      await _imapService.connectAndAuthenticate(
        account: account,
        credentials: credentials,
      );
      _emitState(EmailConnectionState.connected);
    } catch (e) {
      _emitState(EmailConnectionState.error);
      if (e is ConnectionFailure) {
        _networkChecker.invalidateCache();
        unawaited(_networkChecker.hasNetworkConnection(forceRefresh: true));
      }
      rethrow;
    }
  }

  @override
  Future<void> disconnect() async {
    await _imapService.disconnect();
    _activeAccount = null;
    _activeCredentials = null;
    _emitState(EmailConnectionState.disconnected);
  }

  @override
  Future<bool> supportsIdle() => _imapService.supportsIdle();

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) =>
      _imapService.startIdle(mailbox: mailbox);

  @override
  Future<void> stopIdle() => _imapService.stopIdle();

  @override
  Future<List<EmailMailbox>> listMailboxes() {
    return _imapService.listMailboxes();
  }

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) {
    return _imapService.selectMailbox(mailbox);
  }

  @override
  Future<List<EmailMessage>> fetchMessages({int page = 1, int pageSize = 25}) {
    return _imapService.fetchMessages(page: page, pageSize: pageSize);
  }

  @override
  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  }) {
    return _imapService.updateMessageFlags(
      sequenceId: sequenceId,
      uid: uid,
      isRead: isRead,
      isStarred: isStarred,
    );
  }

  @override
  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  }) {
    return _imapService.updateMultipleMessageFlags(
      sequenceIds: sequenceIds,
      uids: uids,
      isRead: isRead,
      isStarred: isStarred,
    );
  }

  @override
  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  }) {
    return _imapService.searchMessages(query: query, mailbox: mailbox);
  }

  @override
  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  }) {
    return _imapService.moveMessages(
      sequenceIds: sequenceIds,
      uids: uids,
      targetMailboxPath: targetMailboxPath,
    );
  }

  @override
  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  }) {
    return _imapService.deleteMessages(
      sequenceIds: sequenceIds,
      uids: uids,
      permanent: permanent,
    );
  }

  static const Set<String> _autoSaveSentProviders = <String>{
    'gmail',
    'google',
    'outlook',
    'office365',
    'hotmail',
    'live',
    'yahoo',
    'icloud',
  };

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {
    ConnectionValidator.validateAccount(account);
    final sentMime = await _smtpService.sendEmail(
      account: account,
      credentials: credentials,
      request: request,
    );

    final providerId = account.providerInfo.providerId.toLowerCase();
    if (_autoSaveSentProviders.contains(providerId)) {
      return;
    }

    await _appendToSentMailboxBestEffort(
      account: account,
      credentials: credentials,
      sentMime: sentMime,
    );
  }

  Future<void> _appendToSentMailboxBestEffort({
    required EmailAccount account,
    required AccountCredentials credentials,
    required em.MimeMessage sentMime,
  }) async {
    final imap = EnoughMailImapService();
    try {
      await imap.connectAndAuthenticate(
        account: account,
        credentials: credentials,
      );
      final mailboxes = await imap.listMailboxes();
      final sentMailbox = _resolveSentMailbox(mailboxes);
      if (sentMailbox != null) {
        await imap.appendSentMessage(
          message: sentMime,
          targetMailboxPath: sentMailbox.encodedPath,
        );
        AppLogger.info(
          'IMAP',
          'Saved sent copy to "${sentMailbox.name}" (${sentMailbox.encodedPath})',
        );
      } else {
        AppLogger.warning(
          'IMAP',
          'No Sent mailbox found for ${account.emailAddress}; skipping Sent copy',
        );
      }
    } catch (e) {
      // Never fail an already-delivered SMTP send if IMAP APPEND fails.
      AppLogger.warning(
        'IMAP',
        'Could not append sent copy to Sent mailbox: $e',
      );
    } finally {
      await imap.disconnect();
    }
  }

  EmailMailbox? _resolveSentMailbox(List<EmailMailbox> mailboxes) {
    final byRole = mailboxes.cast<EmailMailbox?>().firstWhere(
      (m) => m != null && m.role == MailboxRole.sent && m.isSelectable,
      orElse: () => null,
    );
    if (byRole != null) return byRole;

    final candidates = MailboxRoleConfig.of(MailboxRole.sent).fallbackNames;
    for (final candidate in candidates) {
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
}
