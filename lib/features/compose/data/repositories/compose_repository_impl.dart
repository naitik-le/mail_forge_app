import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/core/validation/attachment_validator.dart';
import 'package:mail_forge/core/validation/email_compose_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/domain/entities/email_send_result.dart';
import 'package:mail_forge/features/compose/domain/repositories/compose_repository.dart';
import 'package:mail_forge/features/compose/domain/services/reply_forward_builder.dart';
import 'package:mail_forge/features/inbox/data/repositories/inbox_repository_impl.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/services/email/models/email_send_request.dart';
import 'package:mail_forge/services/security/oauth_token_manager.dart';

/// Coordinates draft persistence, validation, MIME request building, and SMTP sending.
class ComposeRepositoryImpl implements ComposeRepository {
  ComposeRepositoryImpl({
    required DraftLocalDataSource draftDataSource,
    required AuthSessionCoordinator authSessionCoordinator,
    required EmailEngineFactory engineFactory,
    bool validateAttachmentFilesOnSend = true,
  }) : _draftDataSource = draftDataSource,
       _authSessionCoordinator = authSessionCoordinator,
       _engineFactory = engineFactory,
       _validateAttachmentFilesOnSend = validateAttachmentFilesOnSend;

  final DraftLocalDataSource _draftDataSource;
  final AuthSessionCoordinator _authSessionCoordinator;
  final EmailEngineFactory _engineFactory;
  final bool _validateAttachmentFilesOnSend;

  @override
  Future<EmailDraft> saveDraft(EmailDraft draft) async {
    final normalized = draft.copyWith(updatedAt: DateTime.now().toUtc());
    await _draftDataSource.upsertDraft(normalized);
    return normalized;
  }

  @override
  Future<List<EmailDraft>> getDraftsForAccount(String accountId) {
    return _draftDataSource.readDraftsByAccount(accountId);
  }

  @override
  Future<EmailDraft?> getDraftById({required String accountId, required String draftId}) {
    return _draftDataSource.readDraftById(accountId: accountId, draftId: draftId);
  }

  @override
  Future<void> deleteDraft({required String accountId, required String draftId}) {
    return _draftDataSource.deleteDraft(accountId: accountId, draftId: draftId);
  }

  @override
  Future<EmailSendResult> sendDraft({required EmailAccount account, required EmailDraft draft, void Function(double progress)? onProgress}) async {
    if (draft.accountId != account.id) {
      throw const ValidationFailure(message: 'Selected account does not match the draft account.');
    }

    EmailComposeValidator.validateDraftForSend(draft);

    for (final attachment in draft.attachments) {
      AttachmentValidator.validateAttachment(attachment, checkFileExists: _validateAttachmentFilesOnSend);
    }
    AttachmentValidator.validateTotalSize(
      draft.attachments,
      maxTotalBytes: AttachmentValidator.maxTotalBytesForProvider(account.providerInfo.providerId),
    );

    onProgress?.call(0.15);

    final credentials = await _authSessionCoordinator.resolveValidCredentials(account);

    onProgress?.call(0.35);

    final domain = account.emailAddress.split('@').last;
    final generatedMessageId = '<mf.${DateTime.now().microsecondsSinceEpoch}@$domain>';

    final ref = draft.reference;
    final String? inReplyTo = ref?.inReplyTo ?? ref?.originalMessageId;
    final List<String> references = ref == null
        ? const <String>[]
        : <String>{
            ...ref.references,
            if (ref.originalMessageId != null && ref.originalMessageId!.isNotEmpty) ref.originalMessageId!,
          }.toList(growable: false);

    final String? outgoingHtml = draft.isHtmlEnabled
        ? ReplyForwardBuilder.composeOutgoingHtml(
            userHtml: draft.htmlBody ?? '',
            mode: draft.mode,
            reference: ref,
            includeQuotedMessage: draft.includeQuotedMessage,
          )
        : null;
    // If the user pasted HTML tags into the editor in HTML + Plain mode, derive
    // readable plain text for the text/plain MIME alternative.
    final effectiveUserPlain =
        (draft.isHtmlEnabled &&
                draft.htmlBody != null &&
                draft.plainTextBody.contains('<') &&
                draft.plainTextBody.contains('>'))
            ? EmailBodyFormatter.parse(html: draft.htmlBody).mainBody
            : draft.plainTextBody;
    final outgoingPlainText = ReplyForwardBuilder.composeOutgoingPlainText(
      userPlainText: effectiveUserPlain,
      mode: draft.mode,
      reference: ref,
      includeQuotedMessage: draft.includeQuotedMessage,
    );

    final request = EmailSendRequest(
      from: EmailParticipant(emailAddress: account.emailAddress, displayName: account.displayName),
      to: _mapParticipants(draft.to),
      cc: _mapParticipants(draft.cc),
      bcc: _mapParticipants(draft.bcc),
      subject: EmailComposeValidator.sanitizeHeaderText(draft.subject),
      plainTextBody: outgoingPlainText,
      htmlBody: outgoingHtml,
      attachments: draft.attachments
          .where((a) => (a.filePath != null && a.filePath!.trim().isNotEmpty) || (a.bytes != null && a.bytes!.isNotEmpty))
          .map((a) => EmailOutgoingAttachment(fileName: a.fileName, mimeType: a.mimeType, filePath: a.filePath, bytes: a.bytes))
          .toList(growable: false),
      inReplyTo: inReplyTo,
      references: references,
      messageId: generatedMessageId,
    );

    final engine = _engineFactory();
    try {
      onProgress?.call(0.6);
      AppLogger.info('COMPOSE', 'Sending message via ${account.emailAddress} (${draft.attachments.length} attachments)');
      await engine.sendEmail(account: account, credentials: credentials, request: request);
      AppLogger.info('COMPOSE', 'Message sent successfully via ${account.emailAddress} (messageId=$generatedMessageId)');
      onProgress?.call(1.0);

      await _draftDataSource.deleteDraft(accountId: account.id, draftId: draft.id);

      return EmailSendResult(
        accountId: account.id,
        messageId: generatedMessageId,
        sentAt: DateTime.now().toUtc(),
        recipientCount: draft.to.length + draft.cc.length + draft.bcc.length,
      );
    } on EmailFailure catch (e) {
      AppLogger.error('COMPOSE', 'Send failed: ${e.message}', e);
      rethrow;
    } catch (e) {
      AppLogger.error('COMPOSE', 'Unexpected send error', e);
      throw const ProtocolFailure(message: 'Failed to send email. Your draft has been preserved.', isRetryable: true);
    }
  }

  List<EmailParticipant> _mapParticipants(List<EmailRecipient> recipients) {
    return recipients
        .map(
          (r) => EmailParticipant(
            emailAddress: r.emailAddress.trim(),
            displayName: r.displayName != null ? EmailComposeValidator.sanitizeHeaderText(r.displayName!) : null,
          ),
        )
        .toList(growable: false);
  }
}
