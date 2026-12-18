import 'package:flutter/foundation.dart';

import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_send_result.dart';

const Object _composeUnset = Object();

/// Explicit lifecycle states for email composition and sending.
enum ComposeStatus {
  initial,
  editing,
  savingDraft,
  draftSaved,
  sending,
  sent,
  sendFailed,
  validationError,
}

/// Immutable Riverpod state for the MailForge Compose workflow.
@immutable
class EmailCompositionState {
  const EmailCompositionState({
    required this.draft,
    this.status = ComposeStatus.initial,
    this.isCcBccExpanded = false,
    this.sendProgress,
    this.errorMessage,
    this.draftStatusMessage,
    this.lastSavedAt,
    this.lastSendResult,
  });

  final EmailDraft draft;
  final ComposeStatus status;
  final bool isCcBccExpanded;
  final double? sendProgress;
  final String? errorMessage;
  final String? draftStatusMessage;
  final DateTime? lastSavedAt;
  final EmailSendResult? lastSendResult;

  bool get isSending => status == ComposeStatus.sending;
  bool get isSavingDraft => status == ComposeStatus.savingDraft;

  EmailCompositionState copyWith({
    EmailDraft? draft,
    ComposeStatus? status,
    bool? isCcBccExpanded,
    Object? sendProgress = _composeUnset,
    Object? errorMessage = _composeUnset,
    Object? draftStatusMessage = _composeUnset,
    Object? lastSavedAt = _composeUnset,
    Object? lastSendResult = _composeUnset,
  }) {
    return EmailCompositionState(
      draft: draft ?? this.draft,
      status: status ?? this.status,
      isCcBccExpanded: isCcBccExpanded ?? this.isCcBccExpanded,
      sendProgress: identical(sendProgress, _composeUnset)
          ? this.sendProgress
          : sendProgress as double?,
      errorMessage: identical(errorMessage, _composeUnset)
          ? this.errorMessage
          : errorMessage as String?,
      draftStatusMessage: identical(draftStatusMessage, _composeUnset)
          ? this.draftStatusMessage
          : draftStatusMessage as String?,
      lastSavedAt: identical(lastSavedAt, _composeUnset)
          ? this.lastSavedAt
          : lastSavedAt as DateTime?,
      lastSendResult: identical(lastSendResult, _composeUnset)
          ? this.lastSendResult
          : lastSendResult as EmailSendResult?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailCompositionState &&
        other.draft == draft &&
        other.status == status &&
        other.isCcBccExpanded == isCcBccExpanded &&
        other.sendProgress == sendProgress &&
        other.errorMessage == errorMessage &&
        other.draftStatusMessage == draftStatusMessage &&
        other.lastSavedAt == lastSavedAt &&
        other.lastSendResult == lastSendResult;
  }

  @override
  int get hashCode => Object.hash(
    draft,
    status,
    isCcBccExpanded,
    sendProgress,
    errorMessage,
    draftStatusMessage,
    lastSavedAt,
    lastSendResult,
  );
}
