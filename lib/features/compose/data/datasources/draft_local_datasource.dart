import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';

/// Account-isolated local persistence contract for [EmailDraft] records.
abstract interface class DraftLocalDataSource {
  Future<void> upsertDraft(EmailDraft draft);

  Future<List<EmailDraft>> readDraftsByAccount(String accountId);

  Future<EmailDraft?> readDraftById({
    required String accountId,
    required String draftId,
  });

  Future<void> deleteDraft({
    required String accountId,
    required String draftId,
  });
}

/// In-memory [DraftLocalDataSource] for isolated unit and widget tests.
class InMemoryDraftLocalDataSource implements DraftLocalDataSource {
  final Map<String, EmailDraft> _drafts = <String, EmailDraft>{};

  @override
  Future<void> upsertDraft(EmailDraft draft) async {
    _drafts[draft.id] = draft;
  }

  @override
  Future<List<EmailDraft>> readDraftsByAccount(String accountId) async {
    final items =
        _drafts.values
            .where((d) => d.accountId == accountId)
            .toList(growable: false)
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return items;
  }

  @override
  Future<EmailDraft?> readDraftById({
    required String accountId,
    required String draftId,
  }) async {
    final draft = _drafts[draftId];
    if (draft == null || draft.accountId != accountId) {
      return null;
    }
    return draft;
  }

  @override
  Future<void> deleteDraft({
    required String accountId,
    required String draftId,
  }) async {
    final existing = _drafts[draftId];
    if (existing != null && existing.accountId == accountId) {
      _drafts.remove(draftId);
    }
  }
}
