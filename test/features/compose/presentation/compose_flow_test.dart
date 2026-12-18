import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/accounts/data/datasources/account_local_datasource.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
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

class _FlowSmtpEngine implements EmailProtocolEngine {
  _FlowSmtpEngine({this.failWith, this.onSend});

  final Object? failWith;
  final void Function(EmailAccount account, EmailSendRequest request)? onSend;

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
    if (failWith != null) throw failWith!;
    onSend?.call(account, request);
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

EmailAccount _acc(String id, String email, {bool isDefault = false}) {
  return EmailAccount(
    id: id,
    emailAddress: email,
    displayName: 'User $id',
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
    isDefault: isDefault,
  );
}

void main() {
  group('ComposeScreen application flows', () {
    testWidgets('shows empty-account state and Back action when no accounts exist', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(
              InMemoryAccountLocalDataSource(),
            ),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            draftLocalDataSourceProvider.overrideWithValue(
              InMemoryDraftLocalDataSource(),
            ),
            credentialVaultProvider.overrideWithValue(_Vault()),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ComposeScreen(),
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('No email account connected'), findsOneWidget);
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets(
      'Reply All pre-fills recipients/headers/CC, toggles HTML, commits text on Send, and pops',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final draftsDs = InMemoryDraftLocalDataSource();
        final vault = _Vault();
        final acc1 = _acc('acc-1', 'me@example.com', isDefault: true);
        final acc2 = _acc('acc-2', 'work@example.com');
        await accountsDs.upsert(acc1);
        await accountsDs.upsert(acc2);
        await vault.storeCredentials(
          credentialKey: acc1.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-1'),
        );
        await vault.storeCredentials(
          credentialKey: acc2.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-2'),
        );

        EmailAccount? sentFrom;
        EmailSendRequest? sentRequest;

        final container = ProviderContainer(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            draftLocalDataSourceProvider.overrideWithValue(draftsDs),
            credentialVaultProvider.overrideWithValue(vault),
            emailEngineFactoryProvider.overrideWithValue(
              () => _FlowSmtpEngine(
                onSend: (a, r) {
                  sentFrom = a;
                  sentRequest = r;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        const refMessage = EmailMessageReference(
          originalAccountId: 'acc-1',
          originalMessageKey: 'uid:10',
          originalMessageId: '<orig-10@example.com>',
          references: ['<root@example.com>'],
          originalSubject: 'Budget Review',
          originalSender: EmailRecipient(
            emailAddress: 'boss@example.com',
            displayName: 'Boss',
          ),
          originalTo: [EmailRecipient(emailAddress: 'me@example.com')],
          originalCc: [EmailRecipient(emailAddress: 'finance@example.com')],
          originalPlainText: 'Please review Q4 numbers.',
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ComposeScreen(
                            args: ComposeScreenArgs(
                              mode: ComposeMode.replyAll,
                              reference: refMessage,
                            ),
                          ),
                        ),
                      );
                    },
                    child: const Text('ReplyAll'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('ReplyAll'));
        await tester.pumpAndSettle();

        expect(find.text('Reply All'), findsOneWidget);
        expect(find.text('Boss'), findsOneWidget);
        expect(find.text('finance@example.com'), findsOneWidget);
        expect(find.text('Re: Budget Review'), findsOneWidget);

        // Editable body TextField starts empty (quoted original not pre-filled in TextField)
        final textFields = find.byType(TextField);
        final bodyField = tester.widget<TextField>(textFields.at(4));
        expect(bodyField.controller?.text, isEmpty);
        expect(find.text('Original message'), findsOneWidget);

        // Expand quoted message inline and open bottom sheet preview
        await tester.ensureVisible(find.byTooltip('Show quoted text'));
        await tester.tap(find.byTooltip('Show quoted text'));
        await tester.pumpAndSettle();
        expect(find.text('Please review Q4 numbers.'), findsOneWidget);

        await tester.tap(find.byTooltip('View original message'));
        await tester.pumpAndSettle();
        expect(find.text('Budget Review'), findsWidgets);
        Navigator.of(tester.element(find.byType(ComposeScreen))).pop();
        await tester.pumpAndSettle();

        // Type user reply in the empty body TextField
        await tester.ensureVisible(textFields.at(4));
        await tester.enterText(textFields.at(4), 'Looks good to me.');
        await tester.pump();

        // Switch From account to acc-2
        await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
        await tester.tap(find.byType(DropdownButtonFormField<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('User acc-2 <work@example.com>').last);
        await tester.pumpAndSettle();

        // Toggle HTML + Plain mode
        await tester.ensureVisible(find.text('HTML + Plain'));
        await tester.tap(find.text('HTML + Plain'));
        await tester.pump();

        // Type uncommitted recipient in BCC field (3rd TextField) without pressing Enter
        await tester.ensureVisible(textFields.at(2));
        await tester.enterText(textFields.at(2), 'audit@example.com');
        await tester.pump();

        // Tap Send -> auto-commits BCC, sends combined reply + quoted mail from acc-2, pops
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();

        expect(find.byType(ComposeScreen), findsNothing);
        expect(sentFrom?.id, 'acc-2');
        expect(sentRequest?.to.map((r) => r.emailAddress), ['boss@example.com']);
        expect(sentRequest?.cc.map((r) => r.emailAddress), ['finance@example.com']);
        expect(sentRequest?.bcc.map((r) => r.emailAddress), ['audit@example.com']);
        expect(sentRequest?.plainTextBody, contains('Looks good to me.'));
        expect(sentRequest?.plainTextBody, contains('Please review Q4 numbers.'));
        expect(sentRequest?.htmlBody, contains('gmail_quote'));
        expect(
          find.text('Email sent to boss@example.com +2 more.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'restores draft, removes attachment, flushes on PopScope back and close, and handles discard dialog',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final draftsDs = InMemoryDraftLocalDataSource();
        final vault = _Vault();
        final acc1 = _acc('acc-1', 'me@example.com', isDefault: true);
        await accountsDs.upsert(acc1);

        final now = DateTime.utc(2026, 12, 10);
        final initialDraft = EmailDraft(
          id: 'draft-restore',
          accountId: acc1.id,
          to: const [EmailRecipient(emailAddress: 'peer@example.com')],
          subject: 'Saved Subject',
          plainTextBody: 'Saved Body',
          attachments: const [
            EmailAttachment(
              id: 'att-1',
              fileName: 'brief.pdf',
              mimeType: 'application/pdf',
              sizeBytes: 2048,
            ),
          ],
          createdAt: now,
          updatedAt: now,
        );
        await draftsDs.upsertDraft(initialDraft);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountLocalDataSourceProvider.overrideWithValue(accountsDs),
              mailCacheDataSourceProvider.overrideWithValue(
                InMemoryMailCacheDataSource(),
              ),
              draftLocalDataSourceProvider.overrideWithValue(draftsDs),
              credentialVaultProvider.overrideWithValue(vault),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ComposeScreen(
                            args: ComposeScreenArgs(initialDraft: initialDraft),
                          ),
                        ),
                      );
                    },
                    child: const Text('Resume'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Resume'));
        await tester.pumpAndSettle();

        expect(find.text('Draft restored'), findsOneWidget);
        expect(find.text('brief.pdf'), findsOneWidget);

        // Remove attachment via tile button
        await tester.ensureVisible(find.byTooltip('Remove attachment'));
        await tester.tap(find.byTooltip('Remove attachment'));
        await tester.pump();
        expect(find.text('brief.pdf'), findsNothing);

        // Edit subject then trigger system back (PopScope) -> flushes draft & pops
        await tester.ensureVisible(find.widgetWithText(TextField, 'Saved Subject'));
        await tester.enterText(
          find.widgetWithText(TextField, 'Saved Subject'),
          'Updated Subject',
        );
        await tester.pump();

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(ComposeScreen), findsNothing);
        final persisted = await draftsDs.readDraftById(
          accountId: acc1.id,
          draftId: 'draft-restore',
        );
        expect(persisted?.subject, 'Updated Subject');
        expect(persisted?.attachments, isEmpty);

        // Reopen and test Discard dialog (Keep vs Discard)
        await tester.tap(find.text('Resume'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Discard draft'));
        await tester.pumpAndSettle();
        expect(find.text('Discard draft?'), findsOneWidget);

        // Tap Keep -> stays on ComposeScreen
        await tester.tap(find.text('Keep'));
        await tester.pumpAndSettle();
        expect(find.byType(ComposeScreen), findsOneWidget);
        expect(
          await draftsDs.readDraftById(
            accountId: acc1.id,
            draftId: 'draft-restore',
          ),
          isNotNull,
        );

        // Tap Discard -> deletes draft & pops
        await tester.tap(find.byTooltip('Discard draft'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.byType(ComposeScreen), findsNothing);
        expect(
          await draftsDs.readDraftById(
            accountId: acc1.id,
            draftId: 'draft-restore',
          ),
          isNull,
        );
      },
    );

    testWidgets(
      'displays error banner and preserves draft on SMTP failure, and saves on close button',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final draftsDs = InMemoryDraftLocalDataSource();
        final vault = _Vault();
        final acc1 = _acc('acc-1', 'me@example.com', isDefault: true);
        await accountsDs.upsert(acc1);
        await vault.storeCredentials(
          credentialKey: acc1.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-1'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              accountLocalDataSourceProvider.overrideWithValue(accountsDs),
              mailCacheDataSourceProvider.overrideWithValue(
                InMemoryMailCacheDataSource(),
              ),
              draftLocalDataSourceProvider.overrideWithValue(draftsDs),
              credentialVaultProvider.overrideWithValue(vault),
              emailEngineFactoryProvider.overrideWithValue(
                () => _FlowSmtpEngine(
                  failWith: const ProtocolFailure(
                    message: 'SMTP mailbox unavailable',
                  ),
                ),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: Builder(
                builder: (context) => Scaffold(
                  body: ElevatedButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ComposeScreen(),
                        ),
                      );
                    },
                    child: const Text('Compose'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Compose'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).first, 'dest@example.com');
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter subject'),
          'Fail Test',
        );
        await tester.pump();

        // Tap Send immediately before autosave fires; draft must still be saved on failure
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();

        // Stays on screen with error banner and preserved draft
        expect(find.byType(ComposeScreen), findsOneWidget);
        expect(find.text('SMTP mailbox unavailable'), findsOneWidget);
        expect((await draftsDs.readDraftsByAccount(acc1.id)).length, 1);

        // Close button saves & pops cleanly
        await tester.tap(find.byTooltip('Save draft & close'));
        await tester.pumpAndSettle();
        expect(find.byType(ComposeScreen), findsNothing);
      },
    );

    testWidgets(
      'opens HTML Preview bottom sheet when HTML + Plain is enabled and shows Compose attachment detail sheets',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final draftsDs = InMemoryDraftLocalDataSource();
        final vault = _Vault();
        final acc1 = _acc('acc-1', 'me@example.com', isDefault: true);
        await accountsDs.upsert(acc1);

        final container = ProviderContainer(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            draftLocalDataSourceProvider.overrideWithValue(draftsDs),
            credentialVaultProvider.overrideWithValue(vault),
          ],
        );
        addTearDown(container.dispose);

        final now = DateTime.utc(2026, 12, 18, 9, 0);
        final draftWithAttachment = EmailDraft(
          id: 'draft-preview',
          accountId: acc1.id,
          mode: ComposeMode.reply,
          to: const [
            EmailRecipient(
              emailAddress: 'snehal@letsenkindle.com',
              displayName: 'Snehal Trapsiya',
            ),
          ],
          subject: 'Re: Test Mail',
          plainTextBody: '',
          attachments: const [
            EmailAttachment(
              id: 'att-compose-1',
              fileName: 'proposal.pdf',
              mimeType: 'application/pdf',
              sizeBytes: 3072,
            ),
          ],
          reference: EmailMessageReference(
            originalAccountId: acc1.id,
            originalMessageKey: 'uid:88',
            originalSubject: 'Test Mail',
            originalSender: const EmailRecipient(
              emailAddress: 'snehal@letsenkindle.com',
              displayName: 'Snehal Trapsiya',
            ),
            originalSentAt: now,
            originalPlainText: 'Original content',
            originalHtmlBody: '<p>Original <b>HTML</b> content</p>',
            originalAttachments: const [
              EmailAttachment(
                id: 'att-orig-1',
                fileName: 'brochure.pdf',
                mimeType: 'application/pdf',
                sizeBytes: 4096,
              ),
            ],
          ),
          createdAt: now,
          updatedAt: now,
        );

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: ComposeScreen(
                args: ComposeScreenArgs(initialDraft: draftWithAttachment),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Preview chip hidden until HTML + Plain is selected
        expect(find.text('Preview'), findsNothing);
        expect(find.text('HTML + Plain'), findsOneWidget);

        await tester.tap(find.text('HTML + Plain'));
        await tester.pumpAndSettle();
        expect(find.text('Preview'), findsOneWidget);

        // Type HTML content in body field and open Preview bottom sheet
        await tester.enterText(find.byType(TextField).last, '<b>Approved</b> update');
        await tester.pump();
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();

        expect(find.text('HTML Preview'), findsOneWidget);
        expect(find.textContaining('Approved'), findsWidgets);
        await tester.tap(find.byTooltip('Close preview'));
        await tester.pumpAndSettle();

        // Tap Compose attachment tile -> opens details sheet
        await tester.ensureVisible(find.text('proposal.pdf'));
        await tester.tap(find.text('proposal.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('Copy Filename'), findsOneWidget);
        expect(find.text('application/pdf • 3.0 KB • Attachment'), findsOneWidget);
        Navigator.of(tester.element(find.text('Copy Filename'))).pop();
        await tester.pumpAndSettle();

        // Expand quoted card and tap original attachment -> opens details sheet
        await tester.ensureVisible(find.byTooltip('Show quoted text'));
        await tester.tap(find.byTooltip('Show quoted text'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('brochure.pdf'));
        await tester.tap(find.text('brochure.pdf'));
        await tester.pumpAndSettle();
        expect(find.text('Copy Filename'), findsOneWidget);
        expect(find.text('application/pdf • 4.0 KB • Attachment'), findsOneWidget);
      },
    );

    testWidgets(
      'renders full table HTML email template with CSS backgrounds, CTA button, and clean plain fallback',
      (tester) async {
        final accountsDs = InMemoryAccountLocalDataSource();
        final draftsDs = InMemoryDraftLocalDataSource();
        final vault = _Vault();
        final acc1 = _acc('acc-1', 'me@example.com', isDefault: true);
        await accountsDs.upsert(acc1);
        await vault.storeCredentials(
          credentialKey: acc1.authReference.credentialKey,
          credentials: const PasswordCredentials(password: 'pw-1'),
        );

        EmailSendRequest? sentRequest;
        final container = ProviderContainer(
          overrides: [
            accountLocalDataSourceProvider.overrideWithValue(accountsDs),
            mailCacheDataSourceProvider.overrideWithValue(
              InMemoryMailCacheDataSource(),
            ),
            draftLocalDataSourceProvider.overrideWithValue(draftsDs),
            credentialVaultProvider.overrideWithValue(vault),
            emailEngineFactoryProvider.overrideWithValue(
              () => _FlowSmtpEngine(onSend: (_, r) => sentRequest = r),
            ),
          ],
        );
        addTearDown(container.dispose);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.light,
              home: const ComposeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        const templateHtml = '''
<!DOCTYPE html>
<html>
  <body style="margin:0; padding:0; background-color:#f4f6f8; font-family:Arial, sans-serif;">
    <table width="100%" cellpadding="0" cellspacing="0" style="padding:24px 0;">
      <tr>
        <td align="center">
          <table width="600" cellpadding="0" cellspacing="0" style="background:#ffffff; border-radius:8px; overflow:hidden;">
            <tr>
              <td style="background:#1a73e8; color:#ffffff; padding:20px 24px; font-size:20px; font-weight:bold;">
                Your Heading Here
              </td>
            </tr>
            <tr>
              <td style="padding:24px; color:#333333; font-size:15px; line-height:1.6;">
                <p style="margin:0 0 16px;">Hi there,</p>
                <p style="margin:0 0 20px;">Write your main message here. Keep inline styles for better compatibility.</p>
                <a href="https://example.com" style="display:inline-block; background:#1a73e8; color:#ffffff; text-decoration:none; padding:12px 20px; border-radius:4px; font-weight:bold;">
                  Take Action
                </a>
              </td>
            </tr>
            <tr>
              <td style="background:#f4f6f8; color:#666666; padding:14px 24px; font-size:12px;">
                Sent from Your Company
              </td>
            </tr>
          </table>
        </td>
      </tr>
    </table>
  </body>
</html>
''';

        await tester.enterText(find.byType(TextField).first, 'user@example.com');
        await tester.enterText(
          find.widgetWithText(TextField, 'Enter subject'),
          'Template Mail',
        );
        await tester.tap(find.text('HTML + Plain'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField).last, templateHtml);
        await tester.pump();
        await tester.ensureVisible(find.text('Preview'));
        await tester.tap(find.text('Preview'));
        await tester.pumpAndSettle();

        // Heading and CTA button render white text over #1a73e8 containers.
        final headingRich = tester.widget<RichText>(
          find
              .byWidgetPredicate(
                (w) =>
                    w is RichText &&
                    w.text.toPlainText().contains('Your Heading Here'),
              )
              .last,
        );
        Color? headingColor;
        headingRich.text.visitChildren((span) {
          if (span is TextSpan &&
              (span.text?.contains('Your Heading Here') ?? false)) {
            headingColor = span.style?.color;
            return false;
          }
          return true;
        });
        expect(headingColor, const Color(0xFFFFFFFF));

        expect(find.text('Hi there,'), findsOneWidget);
        expect(find.text('Take Action'), findsOneWidget);
        expect(find.text('Sent from Your Company'), findsOneWidget);

        await tester.tap(find.byTooltip('Close preview'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();

        expect(sentRequest, isNotNull);
        expect(sentRequest!.htmlBody, contains('Your Heading Here'));
        expect(sentRequest!.htmlBody, isNot(contains('<!DOCTYPE')));
        expect(sentRequest!.plainTextBody, contains('Your Heading Here'));
        expect(sentRequest!.plainTextBody, isNot(contains('<!DOCTYPE')));
      },
    );
  });
}
