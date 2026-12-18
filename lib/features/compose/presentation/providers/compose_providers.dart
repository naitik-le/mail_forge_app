import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/errors/error_message_mapper.dart';
import 'package:mail_forge/core/validation/attachment_validator.dart';
import 'package:mail_forge/core/validation/email_compose_validator.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/features/compose/data/datasources/draft_local_datasource.dart';
import 'package:mail_forge/features/compose/data/datasources/sqlite_draft_local_datasource.dart';
import 'package:mail_forge/features/compose/data/repositories/compose_repository_impl.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_composition_state.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/domain/repositories/compose_repository.dart';
import 'package:mail_forge/features/compose/domain/services/reply_forward_builder.dart';

enum RecipientField { to, cc, bcc }

final draftLocalDataSourceProvider = Provider<DraftLocalDataSource>(
  (ref) => SqliteDraftLocalDataSource(
    database: ref.watch(mailForgeDatabaseProvider),
  ),
);

final composeRepositoryProvider = Provider<ComposeRepository>(
  (ref) => ComposeRepositoryImpl(
    draftDataSource: ref.watch(draftLocalDataSourceProvider),
    authSessionCoordinator: ref.watch(authSessionCoordinatorProvider),
    engineFactory: ref.watch(emailEngineFactoryProvider),
  ),
);

final draftsForAccountProvider = FutureProvider.autoDispose
    .family<List<EmailDraft>, String>(
      (ref, accountId) =>
          ref.watch(composeRepositoryProvider).getDraftsForAccount(accountId),
    );

/// Riverpod notifier managing email composition, debounced autosave,
/// recipient/attachment validation, and SMTP sending.
class ComposeNotifier extends Notifier<EmailCompositionState> {
  static const Duration _autosaveDebounce = Duration(milliseconds: 800);

  Timer? _autosaveTimer;
  EmailDraft? _lastPersistedDraft;

  @override
  EmailCompositionState build() {
    ref.onDispose(() {
      _autosaveTimer?.cancel();
      _autosaveTimer = null;
    });

    final now = DateTime.now().toUtc();
    return EmailCompositionState(
      draft: EmailDraft(
        id: 'draft_${now.microsecondsSinceEpoch}',
        accountId: '',
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  void initializeNew(EmailAccount account) {
    _cancelAutosave();
    _lastPersistedDraft = null;
    final draft = ReplyForwardBuilder.build(
      account: account,
      mode: ComposeMode.newMessage,
    );
    state = EmailCompositionState(draft: draft, status: ComposeStatus.initial);
  }

  void initializeFromDraft(EmailDraft draft) {
    _cancelAutosave();
    _lastPersistedDraft = draft;
    state = EmailCompositionState(
      draft: draft,
      status: ComposeStatus.draftSaved,
      isCcBccExpanded: draft.cc.isNotEmpty || draft.bcc.isNotEmpty,
      draftStatusMessage: 'Draft restored',
      lastSavedAt: draft.updatedAt,
    );
  }

  void initializeReplyOrForward({
    required EmailAccount account,
    required ComposeMode mode,
    required EmailMessageReference reference,
  }) {
    _cancelAutosave();
    _lastPersistedDraft = null;
    final draft = ReplyForwardBuilder.build(
      account: account,
      mode: mode,
      reference: reference,
    );
    state = EmailCompositionState(
      draft: draft,
      status: ComposeStatus.editing,
      isCcBccExpanded: draft.cc.isNotEmpty || draft.bcc.isNotEmpty,
    );
    _scheduleAutosave();
  }

  void switchFromAccount(EmailAccount account) {
    if (state.isSending || state.draft.accountId == account.id) return;
    final nextDraft = state.draft.copyWith(
      accountId: account.id,
      updatedAt: DateTime.now().toUtc(),
    );
    state = state.copyWith(
      draft: nextDraft,
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  void toggleCcBcc() {
    state = state.copyWith(isCcBccExpanded: !state.isCcBccExpanded);
  }

  bool addRecipient({required RecipientField field, required String rawInput}) {
    try {
      final parsed = EmailComposeValidator.parseAndValidateRecipient(rawInput);
      final currentList = switch (field) {
        RecipientField.to => state.draft.to,
        RecipientField.cc => state.draft.cc,
        RecipientField.bcc => state.draft.bcc,
      };
      final updated = EmailComposeValidator.deduplicateRecipients([
        ...currentList,
        parsed,
      ]);

      final nextDraft = switch (field) {
        RecipientField.to => state.draft.copyWith(to: updated),
        RecipientField.cc => state.draft.copyWith(cc: updated),
        RecipientField.bcc => state.draft.copyWith(bcc: updated),
      };

      state = state.copyWith(
        draft: nextDraft,
        status: ComposeStatus.editing,
        errorMessage: null,
      );
      _scheduleAutosave();
      return true;
    } on ValidationFailure catch (e) {
      state = state.copyWith(
        status: ComposeStatus.validationError,
        errorMessage: e.message,
      );
      return false;
    }
  }

  void removeRecipient({
    required RecipientField field,
    required EmailRecipient recipient,
  }) {
    final currentList = switch (field) {
      RecipientField.to => state.draft.to,
      RecipientField.cc => state.draft.cc,
      RecipientField.bcc => state.draft.bcc,
    };
    final updated = currentList
        .where(
          (r) =>
              r.emailAddress.toLowerCase() !=
              recipient.emailAddress.toLowerCase(),
        )
        .toList(growable: false);

    final nextDraft = switch (field) {
      RecipientField.to => state.draft.copyWith(to: updated),
      RecipientField.cc => state.draft.copyWith(cc: updated),
      RecipientField.bcc => state.draft.copyWith(bcc: updated),
    };

    state = state.copyWith(
      draft: nextDraft,
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  void updateSubject(String value) {
    state = state.copyWith(
      draft: state.draft.copyWith(subject: value),
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  void updateBody(String value) {
    final nextHtml = state.draft.isHtmlEnabled
        ? _plainToSimpleHtml(value)
        : null;
    state = state.copyWith(
      draft: state.draft.copyWith(plainTextBody: value, htmlBody: nextHtml),
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  void toggleHtmlMode(bool enabled) {
    final nextHtml = enabled
        ? _plainToSimpleHtml(state.draft.plainTextBody)
        : null;
    state = state.copyWith(
      draft: state.draft.copyWith(isHtmlEnabled: enabled, htmlBody: nextHtml),
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  void toggleIncludeQuotedMessage(bool include) {
    if (state.draft.includeQuotedMessage == include) return;
    state = state.copyWith(
      draft: state.draft.copyWith(includeQuotedMessage: include),
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  bool addAttachments(
    List<EmailAttachment> newAttachments, {
    required String providerId,
    bool checkFileExists = true,
  }) {
    try {
      for (final attachment in newAttachments) {
        AttachmentValidator.validateAttachment(
          attachment,
          checkFileExists: checkFileExists,
        );
      }

      final merged = <EmailAttachment>[
        ...state.draft.attachments,
        ...newAttachments,
      ];
      AttachmentValidator.validateTotalSize(
        merged,
        maxTotalBytes: AttachmentValidator.maxTotalBytesForProvider(providerId),
      );

      state = state.copyWith(
        draft: state.draft.copyWith(attachments: merged),
        status: ComposeStatus.editing,
        errorMessage: null,
      );
      _scheduleAutosave();
      return true;
    } on ValidationFailure catch (e) {
      state = state.copyWith(
        status: ComposeStatus.validationError,
        errorMessage: e.message,
      );
      return false;
    }
  }

  void removeAttachment(String attachmentId) {
    final updated = state.draft.attachments
        .where((a) => a.id != attachmentId)
        .toList(growable: false);
    state = state.copyWith(
      draft: state.draft.copyWith(attachments: updated),
      status: ComposeStatus.editing,
      errorMessage: null,
    );
    _scheduleAutosave();
  }

  Future<void> flushDraftNow() async {
    _cancelAutosave();
    await _persistDraftIfChanged();
  }

  Future<void> deleteCurrentDraft() async {
    _cancelAutosave();
    if (state.draft.accountId.isEmpty) return;
    await ref
        .read(composeRepositoryProvider)
        .deleteDraft(accountId: state.draft.accountId, draftId: state.draft.id);
    _lastPersistedDraft = null;
  }

  Future<bool> send(EmailAccount account) async {
    if (state.isSending) {
      return false;
    }

    _cancelAutosave();

    final draftToSend = state.draft.accountId == account.id
        ? state.draft
        : state.draft.copyWith(accountId: account.id);

    try {
      EmailComposeValidator.validateDraftForSend(draftToSend);
    } on ValidationFailure catch (e) {
      state = state.copyWith(
        status: ComposeStatus.validationError,
        errorMessage: e.message,
      );
      return false;
    }

    state = state.copyWith(
      draft: draftToSend,
      status: ComposeStatus.sending,
      sendProgress: 0.05,
      errorMessage: null,
    );

    try {
      final result = await ref
          .read(composeRepositoryProvider)
          .sendDraft(
            account: account,
            draft: draftToSend,
            onProgress: (progress) {
              if (!ref.mounted) return;
              if (state.status == ComposeStatus.sending) {
                state = state.copyWith(sendProgress: progress);
              }
            },
          );
      if (!ref.mounted) return true;
      _lastPersistedDraft = null;
      state = state.copyWith(
        status: ComposeStatus.sent,
        sendProgress: 1.0,
        lastSendResult: result,
        errorMessage: null,
      );
      return true;
    } catch (e) {
      if (!ref.mounted) return false;
      // Preserve draft before updating status so unsaved drafts are persisted.
      var savedDraft = draftToSend;
      var preserved = false;
      if (draftToSend.accountId.isNotEmpty && draftToSend.hasContent) {
        try {
          savedDraft = await ref
              .read(composeRepositoryProvider)
              .saveDraft(draftToSend);
          _lastPersistedDraft = savedDraft;
          preserved = true;
        } catch (_) {
          // Best-effort draft preservation on send failure.
        }
      }
      if (!ref.mounted) return false;
      state = state.copyWith(
        draft: savedDraft,
        status: ComposeStatus.sendFailed,
        sendProgress: null,
        draftStatusMessage: preserved ? 'Draft preserved' : null,
        errorMessage: ErrorMessageMapper.toUserMessage(
          e,
          fallback: 'Failed to send email. Your draft has been preserved.',
        ),
      );
      return false;
    }
  }

  void _scheduleAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = Timer(_autosaveDebounce, () {
      _persistDraftIfChanged();
    });
  }

  void _cancelAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
  }

  Future<void> _persistDraftIfChanged() async {
    final draft = state.draft;
    if (draft.accountId.isEmpty || !draft.hasContent) {
      return;
    }
    if (_lastPersistedDraft != null &&
        _isSameDraftContent(_lastPersistedDraft!, draft)) {
      return;
    }
    if (state.isSending || state.status == ComposeStatus.sent) {
      return;
    }

    state = state.copyWith(
      status: ComposeStatus.savingDraft,
      draftStatusMessage: 'Saving draft...',
    );

    try {
      final saved = await ref.read(composeRepositoryProvider).saveDraft(draft);
      _lastPersistedDraft = saved;
      if (!state.isSending && state.status != ComposeStatus.sent) {
        state = state.copyWith(
          draft: saved,
          status: ComposeStatus.draftSaved,
          lastSavedAt: saved.updatedAt,
          draftStatusMessage: 'Draft saved',
        );
      }
    } catch (e) {
      if (!state.isSending && state.status != ComposeStatus.sent) {
        state = state.copyWith(
          status: ComposeStatus.editing,
          draftStatusMessage: 'Draft autosave failed',
          errorMessage: ErrorMessageMapper.toUserMessage(
            e,
            fallback: 'Could not autosave draft.',
          ),
        );
      }
    }
  }

  bool _isSameDraftContent(EmailDraft a, EmailDraft b) {
    return a.accountId == b.accountId &&
        a.mode == b.mode &&
        a.subject == b.subject &&
        a.plainTextBody == b.plainTextBody &&
        a.htmlBody == b.htmlBody &&
        a.isHtmlEnabled == b.isHtmlEnabled &&
        a.includeQuotedMessage == b.includeQuotedMessage &&
        a.to.length == b.to.length &&
        a.cc.length == b.cc.length &&
        a.bcc.length == b.bcc.length &&
        a.attachments.length == b.attachments.length;
  }

  static final RegExp _supportedHtmlTagRegex = RegExp(
    r'</?(?:html|head|body|title|meta|b|strong|i|em|u|ins|s|strike|del|p|br|div|span|center|font|blockquote|ul|ol|li|h[1-6]|a|img|table|thead|tbody|tfoot|tr|td|th|code|pre|hr)\b[^>]*>',
    caseSensitive: false,
  );

  static final RegExp _bodyElementRegex = RegExp(
    r'<body\b([^>]*)>(.*?)</body>',
    caseSensitive: false,
    dotAll: true,
  );

  static String _plainToSimpleHtml(String plain) {
    // Allow users who intentionally write or paste HTML emails in HTML + Plain
    // mode to preview and send formatted HTML, while still escaping plain text
    // and stripping unsafe script/event attributes.
    if (_supportedHtmlTagRegex.hasMatch(plain)) {
      var sanitized = plain
          .replaceAll(RegExp(r'<!doctype[^>]*>', caseSensitive: false), '')
          .replaceAll(
            RegExp(
              r'<(script|head|title)\b[^>]*>.*?</\1>',
              caseSensitive: false,
              dotAll: true,
            ),
            '',
          )
          .replaceAll(
            RegExp(
              r'\son[a-z]+\s*=\s*("[^"]*"|\x27[^\x27]*\x27|[^\s>]+)',
              caseSensitive: false,
            ),
            '',
          );
      final bodyMatch = _bodyElementRegex.firstMatch(sanitized);
      if (bodyMatch != null) {
        final bodyAttrs = bodyMatch.group(1)?.trim() ?? '';
        final bodyInner = bodyMatch.group(2)?.trim() ?? '';
        sanitized = bodyAttrs.isNotEmpty
            ? '<div $bodyAttrs>$bodyInner</div>'
            : bodyInner;
      } else {
        sanitized = sanitized
            .replaceAll(RegExp(r'</?html\b[^>]*>', caseSensitive: false), '')
            .replaceAll(RegExp(r'</?body\b[^>]*>', caseSensitive: false), '');
      }
      final hasBlockTags = RegExp(
        r'<(?:p|div|table|blockquote|ul|ol|h[1-6])\b',
        caseSensitive: false,
      ).hasMatch(sanitized);
      if (!hasBlockTags) {
        sanitized = '<p>${sanitized.replaceAll('\n', '<br>')}</p>';
      }
      return sanitized.trim();
    }

    final escaped = plain
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('\n', '<br>');
    return '<p>$escaped</p>';
  }
}

final composeNotifierProvider =
    NotifierProvider.autoDispose<ComposeNotifier, EmailCompositionState>(
      ComposeNotifier.new,
    );
