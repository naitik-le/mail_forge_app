import 'dart:convert';
import 'dart:typed_data';

import 'package:enough_mail/enough_mail.dart' as em;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/features/accounts/domain/entities/auth_method.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/domain/entities/server_endpoint.dart';
import 'package:mail_forge/features/inbox/data/datasources/mail_cache_datasource.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_search_query.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_thread.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/email_detail_sheet.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/email_engine.dart';
import 'package:mail_forge/services/email/imap/enough_mail_imap_service.dart';
import 'package:mail_forge/services/email/models/discovered_server_config.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/account_credentials.dart';
import 'package:mail_forge/services/security/credential_vault.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

// Valid 1x1 transparent PNG image bytes.
final Uint8List _samplePngBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeVault implements CredentialVault {
  @override
  Future<void> deleteCredentials(String credentialKey) async {}

  @override
  Future<bool> hasCredentials(String credentialKey) async => true;

  @override
  Future<AccountCredentials?> readCredentials(String credentialKey) async =>
      const PasswordCredentials(password: 'pw');

  @override
  Future<void> storeCredentials({
    required String credentialKey,
    required AccountCredentials credentials,
  }) async {}
}

class _FakeEngine implements EmailProtocolEngine {
  _FakeEngine(this.remoteMessages);

  final List<EmailMessage> remoteMessages;

  @override
  Stream<EmailConnectionState> get connectionStateStream =>
      const Stream<EmailConnectionState>.empty();

  @override
  EmailConnectionState get currentState => EmailConnectionState.connected;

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
  }) async => remoteMessages;

  @override
  Future<List<EmailMailbox>> listMailboxes() async => const [
    EmailMailbox(name: 'INBOX', encodedPath: 'INBOX', role: MailboxRole.inbox),
    EmailMailbox(
      name: 'Archive',
      encodedPath: 'Archive',
      role: MailboxRole.archive,
    ),
  ];

  @override
  Future<void> reconnect() async {}

  @override
  Future<EmailMailbox> selectMailbox(EmailMailbox mailbox) async => mailbox;

  @override
  Future<void> sendEmail({
    required EmailAccount account,
    required AccountCredentials credentials,
    required EmailSendRequest request,
  }) async {}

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
  }) async => EmailSearchPage(
    messages: remoteMessages,
    totalCount: remoteMessages.length,
    hasMore: false,
  );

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

EmailAccount _testAccount() {
  return const EmailAccount(
    id: 'acc-1',
    emailAddress: 'me@example.com',
    displayName: 'Me',
    username: 'me@example.com',
    incomingServer: ServerEndpointConfig(
      hostname: 'imap.example.com',
      port: 993,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: false,
      incomingProtocol: IncomingProtocol.imap,
    ),
    outgoingServer: ServerEndpointConfig(
      hostname: 'smtp.example.com',
      port: 465,
      securityMode: TlsSecurityMode.sslTls,
      isOutgoing: true,
    ),
    authReference: EmailAuthReference(
      credentialKey: 'cred-1',
      method: EmailAuthMethod.password,
    ),
  );
}

void main() {
  group('EnoughMailImapService inline & attachment MIME parsing', () {
    test(
      'extracts inline CID images, unnamed-disposition images, and attachments',
      () {
        final b64Png = base64Encode(_samplePngBytes);
        final rawMime =
            '''
From: sender@example.com
To: me@example.com
Subject: HTML + Inline + Attachment
MIME-Version: 1.0
Content-Type: multipart/mixed; boundary="MIXED"

--MIXED
Content-Type: multipart/related; boundary="RELATED"

--RELATED
Content-Type: text/html; charset="utf-8"

<html><head><title>Ignored Title</title></head><body><h1>Hello</h1><p>See <img src="cid:logo@example.com" alt="Logo"></p></body></html>
--RELATED
Content-Type: image/png; name="logo.png"
Content-Disposition: inline; filename="logo.png"
Content-ID: <logo@example.com>
Content-Transfer-Encoding: base64

$b64Png
--RELATED--
--MIXED
Content-Type: image/png; name="chart.png"
Content-Transfer-Encoding: base64

$b64Png
--MIXED
Content-Type: application/pdf; name="spec.pdf"
Content-Disposition: attachment; filename="spec.pdf"
Content-Transfer-Encoding: base64

JVBERi0xLjQK
--MIXED--
'''
                .replaceAll('\n', '\r\n');

        final mime = em.MimeMessage.parseFromText(rawMime);
        final parsed = EnoughMailImapService().mapMimeMessage(mime);

        expect(parsed.htmlBody, contains('<h1>Hello</h1>'));
        expect(parsed.attachments.length, 3);

        final inlineLogo = parsed.attachments.firstWhere(
          (a) => a.fileName == 'logo.png',
        );
        expect(inlineLogo.isInline, isTrue);
        expect(inlineLogo.contentId, 'logo@example.com');
        expect(inlineLogo.bytes, isNotNull);
        expect(inlineLogo.bytes!.length, _samplePngBytes.length);

        final unnamedDispositionImg = parsed.attachments.firstWhere(
          (a) => a.fileName == 'chart.png',
        );
        expect(unnamedDispositionImg.isImage, isTrue);
        expect(unnamedDispositionImg.bytes, isNotNull);

        final pdf = parsed.attachments.firstWhere(
          (a) => a.fileName == 'spec.pdf',
        );
        expect(pdf.mimeType, 'application/pdf');
      },
    );
  });

  group('InboxRepositoryImpl & MailCacheDataSource body caching', () {
    test(
      'caches attachment-only messages, search results, and preserves bodies on move',
      () async {
        final cache = InMemoryMailCacheDataSource();
        final attachmentOnlyMsg = EmailMessage(
          sequenceId: 1,
          uid: 55,
          subject: 'Photo Only',
          from: const [EmailParticipant(emailAddress: 'a@b.com')],
          attachments: [
            EmailAttachmentMeta(
              fileName: 'photo.png',
              mimeType: 'image/png',
              sizeBytes: _samplePngBytes.length,
              bytes: _samplePngBytes,
            ),
          ],
        );
        final htmlMsg = EmailMessage(
          sequenceId: 2,
          uid: 56,
          subject: 'HTML Newsletter',
          from: const [EmailParticipant(emailAddress: 'news@b.com')],
          htmlBody: '<p><strong>Big Sale</strong> &mdash; 50% off!</p>',
        );

        final repo = InboxRepositoryImpl(
          cacheDataSource: cache,
          authSessionCoordinator: AuthSessionCoordinator(
            credentialVault: _FakeVault(),
          ),
          engineFactory: () => _FakeEngine([attachmentOnlyMsg, htmlMsg]),
        );

        final account = _testAccount();

        // Search caches bodies for server results too
        await repo.searchMessages(
          query: const EmailSearchQuery(text: 'Photo'),
          accounts: [account],
        );
        final bodyAfterSearch = await repo.readCachedBody(
          accountId: account.id,
          mailboxPath: 'INBOX',
          messageKey: 'uid:55',
        );
        expect(bodyAfterSearch, isNotNull);
        expect(bodyAfterSearch!.attachments.single.fileName, 'photo.png');
        expect(bodyAfterSearch.attachments.single.bytes, isNotNull);

        // Sync caches attachment-only and HTML-only bodies
        await repo.syncAccount(account: account);
        final htmlBody = await repo.readCachedBody(
          accountId: account.id,
          mailboxPath: 'INBOX',
          messageKey: 'uid:56',
        );
        expect(htmlBody?.htmlBody, contains('<strong>Big Sale</strong>'));

        // Moving message to Archive moves its cached body too
        final cachedMessages = await repo.getCachedMessages(
          accountId: account.id,
          accounts: [account],
        );
        final target = cachedMessages.firstWhere((m) => m.uid == 56);
        await repo.executeBulkAction(
          accounts: [account],
          messages: [target],
          action: const EmailBulkAction(type: EmailBulkActionType.archive),
        );

        expect(
          await repo.readCachedBody(
            accountId: account.id,
            mailboxPath: 'INBOX',
            messageKey: 'uid:56',
          ),
          isNull,
        );
        final movedBody = await repo.readCachedBody(
          accountId: account.id,
          mailboxPath: 'Archive',
          messageKey: 'uid:56',
        );
        expect(movedBody?.htmlBody, contains('<strong>Big Sale</strong>'));
      },
    );
  });

  group('EmailBodyFormatter HTML improvements', () {
    test(
      'strips head, decodes entities, preserves hrefs, and spaces table cells',
      () {
        const html = '''
<html>
<head><title>Hidden Head Title</title><style>.x{color:red}</style></head>
<body>
  <p>Alice&#8217;s update &mdash; <a href="https://example.com/report">View Report</a></p>
  <table><tr><td>Item</td><td>\$10</td></tr></table>
</body>
</html>''';

        final parts = EmailBodyFormatter.parse(html: html);
        expect(parts.mainBody, isNot(contains('Hidden Head Title')));
        expect(parts.mainBody, contains('Alice’s update —'));
        expect(
          parts.mainBody,
          contains('View Report (https://example.com/report)'),
        );
        expect(parts.mainBody, contains('Item \$10'));
      },
    );
  });

  group('EmailDetailSheet HTML & image attachment rendering', () {
    testWidgets(
      'renders full HTML content instead of preview, shows CID image, and previews attachment with details',
      (tester) async {
        const message = CachedEmailMessage(
          accountId: 'acc-1',
          accountEmail: 'me@example.com',
          accountDisplayName: 'Me',
          mailboxPath: 'INBOX',
          messageKey: 'uid:77',
          sequenceId: 1,
          uid: 77,
          subject: 'Formatted Report',
          senderName: 'Alice',
          senderEmail: 'alice@example.com',
          preview: 'Truncated preview...',
          isRead: false,
          isStarred: false,
          hasAttachments: true,
          attachmentNamesText: 'logo.png, report.pdf',
        );

        final cachedBody = CachedEmailBody(
          accountId: 'acc-1',
          mailboxPath: 'INBOX',
          messageKey: 'uid:77',
          plainTextBody: null,
          htmlBody: '''
<h1>Quarterly Report</h1>
<p>Please review <b>Key Metrics</b> and <a href="https://example.com/dash">Open Dashboard</a>.</p>
<ul><li>Revenue up</li><li>Costs down</li></ul>
<img src="cid:logo@example.com" alt="Company Logo" width="48" height="48">
''',
          attachments: [
            EmailAttachmentMeta(
              fileName: 'logo.png',
              mimeType: 'image/png',
              sizeBytes: _samplePngBytes.length,
              contentId: 'logo@example.com',
              isInline: true,
              bytes: _samplePngBytes,
            ),
            const EmailAttachmentMeta(
              fileName: 'report.pdf',
              mimeType: 'application/pdf',
              sizeBytes: 4096,
              isInline: false,
            ),
          ],
          cachedAt: DateTime.utc(2026, 12, 10),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      EmailDetailSheet.show(
                        context,
                        thread: const EmailThread(
                          threadId: 't-77',
                          accountId: 'acc-1',
                          messages: [message],
                        ),
                        activeMailboxRole: MailboxRole.inbox,
                        readCachedBody: (_) async => cachedBody,
                      );
                    },
                    child: const Text('Open Mail'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Mail'));
        await tester.pumpAndSettle();

        // Full HTML rendered instead of truncated preview
        expect(find.text('Truncated preview...'), findsNothing);
        expect(find.textContaining('Quarterly Report'), findsOneWidget);
        expect(find.textContaining('Key Metrics'), findsOneWidget);
        expect(find.textContaining('Open Dashboard'), findsOneWidget);
        expect(find.textContaining('Revenue up'), findsOneWidget);

        // Attachment details & unified Gmail image card rendered (1 inline in HTML + 1 Gmail card = 2 total, no 3rd chip)
        final expectedPngSize = '${_samplePngBytes.length} B';
        expect(find.text('logo.png'), findsOneWidget);
        expect(find.text('image/png'), findsOneWidget);
        expect(find.text(expectedPngSize), findsOneWidget);
        expect(find.text('report.pdf'), findsOneWidget);
        expect(find.text('application/pdf'), findsOneWidget);
        expect(find.text('4.0 KB'), findsOneWidget);
        expect(find.byType(Image), findsNWidgets(2));

        // Tap inline image in HTML -> opens preview dialog WITH attachment details
        await tester.ensureVisible(find.byType(Image).first);
        await tester.tap(find.byType(Image).first);
        await tester.pumpAndSettle();
        expect(
          find.text('image/png • $expectedPngSize • Inline'),
          findsOneWidget,
        );
        expect(find.text('Copy Filename'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Tap Gmail attachment card -> opens preview dialog WITH details
        await tester.ensureVisible(find.text('logo.png'));
        await tester.tap(find.text('logo.png'));
        await tester.pumpAndSettle();
        expect(
          find.text('image/png • $expectedPngSize • Inline'),
          findsOneWidget,
        );
        expect(find.text('Copy Filename'), findsOneWidget);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        // Tap PDF attachment chip -> opens detail sheet
        await tester.ensureVisible(find.text('report.pdf'));
        await tester.tap(find.text('report.pdf'));
        await tester.pumpAndSettle();
        expect(
          find.text('application/pdf • 4.0 KB • Attachment'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'preserves inline HTML CSS colors, font sizes, and explicit signature image dimensions',
      (tester) async {
        final html = '''
<style>
  a { text-decoration: none; }
  .sig-role { font-size: 80%; color: #444444; }
</style>
<div style="color: rgb(46, 125, 50); font-weight: bold;">Thanks &amp; Regards</div>
<table>
  <tr>
    <td><img src="cid:sig@example.com" width="96" height="96"></td>
    <td>
      <span style="color: #2e7d32; font-size: 13px;"><b>Snehal Trapsiya</b></span><br>
      <span class="sig-role">TL | Let's Enkindle</span><br>
      <a href="mailto:snehalt@example.com"><font size="-1" color="#444444">snehalt@example.com</font></a>
    </td>
  </tr>
</table>
''';
        const message = CachedEmailMessage(
          accountId: 'acc-1',
          accountEmail: 'me@example.com',
          accountDisplayName: 'Me',
          mailboxPath: 'INBOX',
          messageKey: 'uid:79',
          sequenceId: 3,
          uid: 79,
          subject: 'Signature Format',
          senderName: 'Snehal',
          senderEmail: 'snehalt@example.com',
          preview: 'Thanks',
          isRead: true,
          isStarred: false,
          hasAttachments: true,
          attachmentNamesText: 'sig.png',
        );

        final body = CachedEmailBody(
          accountId: 'acc-1',
          mailboxPath: 'INBOX',
          messageKey: 'uid:79',
          htmlBody: html,
          attachments: [
            EmailAttachmentMeta(
              fileName: 'sig.png',
              mimeType: 'image/png',
              sizeBytes: _samplePngBytes.length,
              contentId: 'sig@example.com',
              isInline: true,
              bytes: _samplePngBytes,
            ),
          ],
          cachedAt: DateTime.utc(2026, 12, 10),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => EmailDetailSheet.show(
                    context,
                    thread: const EmailThread(
                      threadId: 't-79',
                      accountId: 'acc-1',
                      messages: [message],
                    ),
                    activeMailboxRole: MailboxRole.inbox,
                    readCachedBody: (_) async => body,
                  ),
                  child: const Text('Open Sig'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Sig'));
        await tester.pumpAndSettle();

        final thanksRich = tester.widget<RichText>(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('Thanks & Regards'),
          ),
        );
        Color? thanksColor;
        thanksRich.text.visitChildren((span) {
          if (span is TextSpan &&
              (span.text?.contains('Thanks') ?? false) &&
              span.style?.color != null) {
            thanksColor = span.style!.color;
            return false;
          }
          return true;
        });
        expect(thanksColor, const Color(0xFF2E7D32));

        final sigRich = tester.widget<RichText>(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('Snehal Trapsiya'),
          ),
        );
        TextStyle? sigStyle;
        sigRich.text.visitChildren((span) {
          if (span is TextSpan &&
              (span.text?.contains('Snehal Trapsiya') ?? false) &&
              span.style != null) {
            sigStyle = span.style;
            return false;
          }
          return true;
        });
        expect(sigStyle?.color, const Color(0xFF2E7D32));
        expect(sigStyle?.fontSize, 13.0);

        final roleRich = tester.widget<RichText>(
          find.byWidgetPredicate(
            (w) =>
                w is RichText &&
                w.text.toPlainText().contains('TL | Let\'s Enkindle'),
          ),
        );
        TextStyle? roleStyle;
        roleRich.text.visitChildren((span) {
          if (span is TextSpan &&
              (span.text?.contains('TL | Let\'s Enkindle') ?? false) &&
              span.style != null) {
            roleStyle = span.style;
            return false;
          }
          return true;
        });
        expect(roleStyle?.color, const Color(0xFF444444));
        expect(roleStyle?.fontSize, closeTo(10.8, 0.2));

        final emailLinkRich = tester.widget<RichText>(
          find
              .byWidgetPredicate(
                (w) =>
                    w is RichText &&
                    w.text.toPlainText().contains('snehalt@example.com'),
              )
              .last,
        );
        TextDecoration? emailLinkDecor;
        emailLinkRich.text.visitChildren((span) {
          if (span is TextSpan &&
              (span.text?.contains('snehalt@example.com') ?? false)) {
            emailLinkDecor = span.style?.decoration;
            return false;
          }
          return true;
        });
        expect(emailLinkDecor, TextDecoration.none);

        final inlineImg = tester.widget<Image>(find.byType(Image).first);
        expect(inlineImg.width, 96.0);
        expect(inlineImg.height, 96.0);
        expect(find.byType(Image), findsNWidgets(2));
        expect(find.text('sig.png'), findsOneWidget);
      },
    );

    testWidgets(
      'renders attached image once in a unified card without duplicate chip thumbnail',
      (tester) async {
        const message = CachedEmailMessage(
          accountId: 'acc-1',
          accountEmail: 'me@example.com',
          accountDisplayName: 'Me',
          mailboxPath: 'INBOX',
          messageKey: 'uid:78',
          sequenceId: 2,
          uid: 78,
          subject: 'Photo Attached',
          senderName: 'Bob',
          senderEmail: 'bob@example.com',
          preview: 'See photo',
          isRead: true,
          isStarred: false,
          hasAttachments: true,
          attachmentNamesText: 'photo.png',
        );

        final cachedBody = CachedEmailBody(
          accountId: 'acc-1',
          mailboxPath: 'INBOX',
          messageKey: 'uid:78',
          plainTextBody: 'Please find the attached photo.',
          htmlBody: null,
          attachments: [
            EmailAttachmentMeta(
              fileName: 'photo.png',
              mimeType: 'image/png',
              sizeBytes: _samplePngBytes.length,
              isInline: false,
              bytes: _samplePngBytes,
            ),
          ],
          cachedAt: DateTime.utc(2026, 12, 10),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () {
                      EmailDetailSheet.show(
                        context,
                        thread: const EmailThread(
                          threadId: 't-78',
                          accountId: 'acc-1',
                          messages: [message],
                        ),
                        activeMailboxRole: MailboxRole.inbox,
                        readCachedBody: (_) async => cachedBody,
                      );
                    },
                    child: const Text('Open Photo Mail'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Photo Mail'));
        await tester.pumpAndSettle();

        final expectedPngSize = '${_samplePngBytes.length} B';
        expect(find.byType(Image), findsOneWidget);
        expect(find.text('photo.png'), findsOneWidget);
        expect(find.text('image/png'), findsOneWidget);
        expect(find.text(expectedPngSize), findsOneWidget);
      },
    );
  });
}
