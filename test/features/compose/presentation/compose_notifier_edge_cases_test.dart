import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_composition_state.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';

class _Vault implements CredentialVault {
  final Map<String, AccountCredentials> store = {};

  @override
  Future<void> deleteCredentials(String credentialKey) async =>
      store.remove(credentialKey);

  @override
  Future<bool> hasCredentials(String credentialKey) async =>
      store.containsKey(credentialKey);

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      store[credentialKey];

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {
    store[credentialKey] = credentials;
  }
}

class _SlowEngine implements EmailProtocolEngine {
  _SlowEngine({this.completer});

  final Completer<void>? completer;
  EmailSendRequest? capturedRequest;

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
  }) async {
    capturedRequest = request;
    if (completer != null) {
      await completer!.future;
    }
  }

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

EmailAccount _account(String id, String email) {
  return EmailAccount(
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
}

void main() {
  group('ComposeNotifier edge cases & draftsForAccountProvider', () {
    test('handles HTML escaping, recipient removal across To/CC/BCC, and draft deletion', () async {
      final drafts = InMemoryDraftLocalDataSource();
      final vault = _Vault();
      final acc1 = _account('a1', 'a1@example.com');
      final acc2 = _account('a2', 'a2@example.com');

      final container = ProviderContainer(
        overrides: [
          draftLocalDataSourceProvider.overrideWithValue(drafts),
          credentialVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(composeNotifierProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(composeNotifierProvider.notifier);

      // deleteCurrentDraft when accountId is empty is a safe no-op
      await notifier.deleteCurrentDraft();
      expect(await drafts.readDraftsByAccount('a1'), isEmpty);

      notifier.initializeNew(acc1);

      // Empty draft flush does not persist
      await notifier.flushDraftNow();
      expect(await drafts.readDraftsByAccount('a1'), isEmpty);

      // Add and remove recipients across To, CC, BCC (case-insensitive)
      expect(
        notifier.addRecipient(
          field: RecipientField.to,
          rawInput: 'Alice@example.com',
        ),
        isTrue,
      );
      expect(
        notifier.addRecipient(
          field: RecipientField.cc,
          rawInput: 'cc@example.com',
        ),
        isTrue,
      );
      expect(
        notifier.addRecipient(
          field: RecipientField.bcc,
          rawInput: 'bcc@example.com',
        ),
        isTrue,
      );
      expect(
        notifier.addRecipient(field: RecipientField.to, rawInput: 'bad-email'),
        isFalse,
      );
      expect(
        container.read(composeNotifierProvider).status,
        ComposeStatus.validationError,
      );

      notifier.removeRecipient(
        field: RecipientField.to,
        recipient: const EmailRecipient(emailAddress: 'alice@example.com'),
      );
      notifier.removeRecipient(
        field: RecipientField.cc,
        recipient: const EmailRecipient(emailAddress: 'CC@EXAMPLE.COM'),
      );
      notifier.removeRecipient(
        field: RecipientField.bcc,
        recipient: const EmailRecipient(emailAddress: 'bcc@example.com'),
      );
      final afterRemove = container.read(composeNotifierProvider).draft;
      expect(afterRemove.to, isEmpty);
      expect(afterRemove.cc, isEmpty);
      expect(afterRemove.bcc, isEmpty);

      // HTML escaping and toggling
      notifier.updateBody('A & B <tag>\nLine 2');
      expect(container.read(composeNotifierProvider).draft.htmlBody, isNull);
      notifier.toggleHtmlMode(true);
      expect(
        container.read(composeNotifierProvider).draft.htmlBody,
        '<p>A &amp; B &lt;tag&gt;<br>Line 2</p>',
      );
      notifier.updateBody('Updated <x>');
      expect(
        container.read(composeNotifierProvider).draft.htmlBody,
        '<p>Updated &lt;x&gt;</p>',
      );
      notifier.toggleHtmlMode(false);
      expect(container.read(composeNotifierProvider).draft.htmlBody, isNull);

      // Switch From account & flush
      notifier.switchFromAccount(acc2);
      expect(container.read(composeNotifierProvider).draft.accountId, 'a2');
      await notifier.flushDraftNow();
      expect(container.read(composeNotifierProvider).draftStatusMessage, 'Draft saved');

      // Second flush without changes is skipped
      await notifier.flushDraftNow();
      expect((await drafts.readDraftsByAccount('a2')).length, 1);

      // draftsForAccountProvider returns persisted drafts
      final loaded = await container.read(draftsForAccountProvider('a2').future);
      expect(loaded.length, 1);

      // Delete draft removes from storage
      await notifier.deleteCurrentDraft();
      expect(await drafts.readDraftsByAccount('a2'), isEmpty);
    });

    test('switchFromAccount is ignored while sending, and removeAttachment removes by id', () async {
      final tempDir = await Directory.systemTemp.createTemp('mailforge_send_');
      addTearDown(() => tempDir.delete(recursive: true));
      final realFile = File('${tempDir.path}/b.txt');
      await realFile.writeAsString('hello');

      final drafts = InMemoryDraftLocalDataSource();
      final vault = _Vault();
      final acc1 = _account('a1', 'a1@example.com');
      final acc2 = _account('a2', 'a2@example.com');
      await vault.storeCredentials(
        credentialKey: acc1.authReference.credentialKey,
        credentials: const PasswordCredentials(password: 'pw'),
      );
      final completer = Completer<void>();
      final engine = _SlowEngine(completer: completer);

      final container = ProviderContainer(
        overrides: [
          draftLocalDataSourceProvider.overrideWithValue(drafts),
          credentialVaultProvider.overrideWithValue(vault),
          emailEngineFactoryProvider.overrideWithValue(() => engine),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(composeNotifierProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(composeNotifierProvider.notifier);
      final now = DateTime.utc(2026, 12, 10);
      notifier.initializeFromDraft(
        EmailDraft(
          id: 'd-1',
          accountId: acc1.id,
          to: const [EmailRecipient(emailAddress: 'r@example.com')],
          subject: 'Hello',
          plainTextBody: 'World',
          attachments: [
            const EmailAttachment(
              id: 'att-1',
              fileName: 'a.txt',
              mimeType: 'text/plain',
              sizeBytes: 10,
            ),
            EmailAttachment(
              id: 'att-2',
              fileName: 'b.txt',
              mimeType: 'text/plain',
              sizeBytes: 5,
              filePath: realFile.path,
            ),
          ],
          createdAt: now,
          updatedAt: now,
        ),
      );

      notifier.removeAttachment('att-1');
      expect(
        container.read(composeNotifierProvider).draft.attachments.map((a) => a.id),
        ['att-2'],
      );

      // Start sending
      final sendFuture = notifier.send(acc1);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(composeNotifierProvider).isSending, isTrue);

      // switchFromAccount must ignore while sending
      notifier.switchFromAccount(acc2);
      expect(container.read(composeNotifierProvider).draft.accountId, acc1.id);

      completer.complete();
      expect(await sendFuture, isTrue);
    });
  });
}
