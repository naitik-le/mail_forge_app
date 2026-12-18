import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';

/// Paginated search result returned by [EmailProtocolEngine.searchMessages].
class EmailSearchPage {
  const EmailSearchPage({
    required this.messages,
    required this.totalCount,
    required this.hasMore,
    this.capabilityNote,
  });

  final List<EmailMessage> messages;
  final int totalCount;
  final bool hasMore;
  final String? capabilityNote;
}

/// Runtime connection state of an email protocol engine instance.
enum EmailConnectionState {
  disconnected,
  connecting,
  connected,
  reconnecting,
  error,
}

/// Contract for discovering provider IMAP/SMTP settings from an email address.
abstract interface class ProviderDiscoveryService {
  Future<DiscoveredServerConfig?> discover(String emailAddress);
}

/// MailForge-owned protocol engine interface decoupling domain and UI layers
/// from any specific third-party email package.
abstract interface class EmailProtocolEngine {
  Stream<EmailConnectionState> get connectionStateStream;

  EmailConnectionState get currentState;

  Future<DiscoveredServerConfig?> discoverSettings(String emailAddress);

  Future<void> verifyConnection({
    required EmailAccount account,
    required AccountCredentials credentials,
  });

  Future<void> connect({
    required EmailAccount account,
    required AccountCredentials credentials,
  });

  Future<void> reconnect();

  Future<void> disconnect();

  Future<bool> supportsIdle();

  Stream<void> startIdle({EmailMailbox? mailbox});

  Future<void> stopIdle();

  Future<List<EmailMailbox>> listMailboxes();

  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox);

  Future<List<EmailMessage>> fetchMessages({int page = 1, int pageSize = 25});

  Future<void> updateMessageFlags({
    required int sequenceId,
    int? uid,
    bool? isRead,
    bool? isStarred,
  });

  Future<void> updateMultipleMessageFlags({
    required List<int> sequenceIds,
    List<int>? uids,
    bool? isRead,
    bool? isStarred,
  });

  Future<EmailSearchPage> searchMessages({
    required EmailSearchQuery query,
    EmailMailbox? mailbox,
  });

  Future<void> moveMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    required String targetMailboxPath,
  });

  Future<void> deleteMessages({
    required List<int> sequenceIds,
    List<int>? uids,
    bool permanent = false,
  });

  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  });
}
