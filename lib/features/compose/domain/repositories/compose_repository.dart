import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_send_result.dart';

/// Domain contract for draft lifecycle and SMTP email sending.
abstract interface class ComposeRepository {
  Future<EmailDraft> saveDraft(EmailDraft draft);

  Future<List<EmailDraft>> getDraftsForAccount(String accountId);

  Future<EmailDraft?> getDraftById({
    required String accountId,
    required String draftId,
  });

  Future<void> deleteDraft({
    required String accountId,
    required String draftId,
  });

  Future<EmailSendResult> sendDraft({
    required EmailAccount account,
    required EmailDraft draft,
    void Function(double progress)? onProgress,
  });
}
