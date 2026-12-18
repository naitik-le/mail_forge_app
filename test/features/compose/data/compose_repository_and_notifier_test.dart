import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/validation/attachment_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/data/repositories/compose_repository_impl.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_composition_state.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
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
  }) async {
    _store[credentialKey] = credentials;
  }
}

class _FakeSmtpEngine implements EmailProtocolEngine {
  _FakeSmtpEngine({this.failWith, this.delay = Duration.zero, this.onSend});

  final Object? failWith;
  final Duration delay;
  final void Function(EmailSendRequest request)? onSend;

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
  Future<bool> supportsIdle() async => false;

  @override
  Stream<void> startIdle({EmailMailbox? mailbox}) => const Stream<void>.empty();

  @override
  Future<void> stopIdle() async {}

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
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    if (failWith != null) {
      throw failWith!;
    }
    onSend?.call(request);
  }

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

class _FailingDraftDataSource extends InMemoryDraftLocalDataSource {
  @override
  Future<void> upsertDraft(EmailDraft draft) async {
    throw const StorageFailure(message: 'Disk full');
  }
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
  group('AttachmentValidator', () {
    test('rejects blocked extensions, missing files, and oversized total', () {
      expect(
        () => AttachmentValidator.validateAttachment(
          const EmailAttachment(
            id: '1',
            fileName: 'malware.exe',
            mimeType: 'application/octet-stream',
            sizeBytes: 100,
            filePath: '/nonexistent/malware.exe',
          ),
          checkFileExists: false,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => AttachmentValidator.validateAttachment(
          const EmailAttachment(
            id: '2',
            fileName: 'missing.pdf',
            mimeType: 'application/pdf',
            sizeBytes: 100,
            filePath: '/definitely/missing/file.pdf',
          ),
          checkFileExists: true,
        ),
        throwsA(isA<ValidationFailure>()),
      );

      expect(
        () => AttachmentValidator.validateTotalSize(const [
          EmailAttachment(
            id: '3',
            fileName: 'big.zip',
            mimeType: 'application/zip',
            sizeBytes: 30 * 1024 * 1024,
          ),
        ], maxTotalBytes: 25 * 1024 * 1024),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('ComposeRepositoryImpl & ComposeNotifier', () {
    test(
      'isolates drafts by account and preserves draft on SMTP failure',
      () async {
        final drafts = InMemoryDraftLocalDataSource();
        final vault = _FakeVault();
        final accA = _account('a', 'a@example.com');
        final accB = _account('b', 'b@example.com');

        await vault.storeCredentials(
          credentialKey: accA.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-a'),
        );

        final repo = ComposeRepositoryImpl(
          draftDataSource: drafts,
          authSessionCoordinator: AuthSessionCoordinator(
            credentialVault: vault,
          ),
          engineFactory: () => _FakeSmtpEngine(
            failWith: const ProtocolFailure(message: 'SMTP 550 rejected'),
          ),
          validateAttachmentFilesOnSend: false,
        );

        final now = DateTime.utc(2026, 12, 8, 12, 0);
        final draftA = EmailDraft(
          id: 'd-a',
          accountId: accA.id,
          to: const [EmailRecipient(emailAddress: 'r@example.com')],
          subject: 'Important',
          plainTextBody: 'Body',
          createdAt: now,
          updatedAt: now,
        );
        await repo.saveDraft(draftA);

        // Account B cannot read Account A's draft
        expect(await repo.getDraftsForAccount(accB.id), isEmpty);
        expect(
          await repo.getDraftById(accountId: accB.id, draftId: 'd-a'),
          isNull,
        );

        // Wrong account cannot send Account A's draft
        await expectLater(
          () => repo.sendDraft(account: accB, draft: draftA),
          throwsA(isA<ValidationFailure>()),
        );

        // SMTP failure preserves draft
        await expectLater(
          () => repo.sendDraft(account: accA, draft: draftA),
          throwsA(isA<ProtocolFailure>()),
        );
        expect(
          await repo.getDraftById(accountId: accA.id, draftId: 'd-a'),
          isNotNull,
        );
      },
    );

    test(
      'successful send passes threading headers, deletes draft, and blocks duplicate sends',
      () async {
        final drafts = InMemoryDraftLocalDataSource();
        final vault = _FakeVault();
        final acc = _account('a', 'a@example.com');
        await vault.storeCredentials(
          credentialKey: acc.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-a'),
        );

        EmailSendRequest? captured;
        var sendCalls = 0;

        final container = ProviderContainer(
          overrides: [
            draftLocalDataSourceProvider.overrideWithValue(drafts),
            credentialVaultProvider.overrideWithValue(vault),
            emailEngineFactoryProvider.overrideWithValue(
              () => _FakeSmtpEngine(
                delay: const Duration(milliseconds: 30),
                onSend: (req) {
                  sendCalls++;
                  captured = req;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final sub = container.listen(composeNotifierProvider, (_, _) {});
        addTearDown(sub.close);

        final notifier = container.read(composeNotifierProvider.notifier);
        notifier.initializeReplyOrForward(
          account: acc,
          mode: ComposeMode.reply,
          reference: const EmailMessageReference(
            originalAccountId: 'a',
            originalMessageKey: 'uid:5',
            originalMessageId: '<orig-5@example.com>',
            references: ['<root@example.com>'],
            originalSubject: 'Hello',
            originalSender: EmailRecipient(emailAddress: 'friend@example.com'),
          ),
        );

        // Trigger two concurrent sends -> second must be ignored
        final f1 = notifier.send(acc);
        final f2 = notifier.send(acc);
        final results = await Future.wait([f1, f2]);

        expect(results[0], isTrue);
        expect(results[1], isFalse);
        expect(sendCalls, 1);
        expect(captured?.inReplyTo, '<orig-5@example.com>');
        expect(captured?.references, [
          '<root@example.com>',
          '<orig-5@example.com>',
        ]);
        expect(
          container.read(composeNotifierProvider).status,
          ComposeStatus.sent,
        );
        expect(await drafts.readDraftsByAccount(acc.id), isEmpty);
      },
    );

    test('handles failed autosave visibly without crashing', () async {
      final vault = _FakeVault();
      final acc = _account('a', 'a@example.com');
      final container = ProviderContainer(
        overrides: [
          draftLocalDataSourceProvider.overrideWithValue(
            _FailingDraftDataSource(),
          ),
          credentialVaultProvider.overrideWithValue(vault),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(composeNotifierProvider, (_, _) {});
      addTearDown(sub.close);

      final notifier = container.read(composeNotifierProvider.notifier);
      notifier.initializeNew(acc);
      notifier.updateSubject('Unsaved subject');
      await notifier.flushDraftNow();

      final state = container.read(composeNotifierProvider);
      expect(state.draftStatusMessage, 'Draft autosave failed');
      expect(state.errorMessage, isNotNull);
    });
  });
}
