import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/core/utils/quoted_history_parser.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/presentation/screens/compose_screen.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_bulk_action.dart';
import 'package:mail_forge/features/inbox/domain/entities/email_thread.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/html_email_body.dart';
import 'package:mail_forge/features/sync/domain/entities/cached_email_body.dart';
import 'package:mail_forge/services/email/models/email_mailbox.dart';
import 'package:mail_forge/services/email/models/email_message.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

/// Shared modal bottom sheet showing full email/thread details, cached body,
/// attachments, and reply/forward/folder actions.
abstract final class EmailDetailSheet {
  /// Opens the detail sheet for [thread] and marks unread messages as read.
  static Future<void> show(
    BuildContext context, {
    required EmailThread thread,
    required MailboxRole activeMailboxRole,
    Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody,
    ValueChanged<List<CachedEmailMessage>>? onMarkThreadRead,
    ValueChanged<CachedEmailMessage>? onToggleRead,
    void Function(List<CachedEmailMessage> messages, EmailBulkAction action)? onThreadAction,
    void Function(CachedEmailMessage message, EmailBulkAction action)? onSingleAction,
    ValueChanged<List<CachedEmailMessage>>? onThreadMoveToFolder,
    ValueChanged<CachedEmailMessage>? onSingleMoveToFolder,
  }) {
    if (onMarkThreadRead != null) {
      onMarkThreadRead(thread.messages);
    } else if (onToggleRead != null) {
      for (final msg in thread.messages) {
        if (!msg.isRead) {
          onToggleRead(msg);
        }
      }
    }

    final message = thread.latestMessage;
    final expansionNotifier = ValueNotifier<_ThreadExpansionState>(_ThreadExpansionState(expandedMessageKey: thread.latestMessage.globalUniqueKey));

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;
        final senderDisplay = message.displaySender;
        final initial = senderDisplay.isEmpty ? '?' : senderDisplay[0].toUpperCase();

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.90),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, 0, AppLayout.spacingMd, AppLayout.spacingMd),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          message.subject,
                          style: theme.textTheme.titleLarge?.copyWith(fontSize: 18, fontWeight: FontWeight.w600),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      // if (thread.isMultiMessage) ...[
                      //   const SizedBox(height: AppLayout.spacingSm),
                      //   Container(
                      //     padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      //     decoration: BoxDecoration(color: colorScheme.primaryContainer, borderRadius: BorderRadius.circular(999)),
                      //     child: Text(
                      //       '${thread.messageCount} messages',
                      //       style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.primary, fontWeight: FontWeight.w700),
                      //     ),
                      //   ),
                      // ],
                      if (onThreadAction != null || onSingleAction != null) ...[
                        if (activeMailboxRole == MailboxRole.trash) ...[
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Restore',
                            icon: const Icon(Icons.restore_from_trash_outlined),
                            action: const EmailBulkAction(type: EmailBulkActionType.restoreFromTrash),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          ),
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Delete Forever',
                            icon: Icon(Icons.delete_forever_outlined, color: colorScheme.error),
                            action: const EmailBulkAction(type: EmailBulkActionType.deletePermanently),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          ),
                        ] else
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Trash',
                            icon: const Icon(Icons.delete_outline),
                            action: const EmailBulkAction(type: EmailBulkActionType.moveToTrash),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          ),
                        if (activeMailboxRole != MailboxRole.trash)
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Archive',
                            icon: const Icon(Icons.archive_outlined),
                            action: const EmailBulkAction(type: EmailBulkActionType.archive),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          ),
                        if (activeMailboxRole == MailboxRole.junk)
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Not Spam',
                            icon: const Icon(Icons.mark_email_read_outlined),
                            action: const EmailBulkAction(type: EmailBulkActionType.markNotSpam),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          )
                        else if (activeMailboxRole != MailboxRole.trash)
                          _buildBulkActionButton(
                            sheetContext: sheetContext,
                            tooltip: 'Spam',
                            icon: const Icon(Icons.report_gmailerrorred_outlined),
                            action: const EmailBulkAction(type: EmailBulkActionType.moveToSpam),
                            thread: thread,
                            message: message,
                            onThreadAction: onThreadAction,
                            onSingleAction: onSingleAction,
                          ),
                      ],
                      if (onThreadMoveToFolder != null || onSingleMoveToFolder != null)
                        IconButton(
                          tooltip: 'Move to folder',
                          icon: const Icon(Icons.drive_file_move_outlined),
                          onPressed: () {
                            Navigator.of(sheetContext).pop();
                            if (onThreadMoveToFolder != null) {
                              onThreadMoveToFolder(thread.messages);
                            } else {
                              onSingleMoveToFolder!(message);
                            }
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: AppLayout.spacingSm),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.only(bottom: AppLayout.spacingXs),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 18,
                                backgroundColor: colorScheme.primaryContainer,
                                foregroundColor: colorScheme.primary,
                                child: Text(initial, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                              ),
                              const SizedBox(width: AppLayout.spacingSm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            senderDisplay,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                                          ),
                                        ),
                                        if (message.receivedAt != null) ...[
                                          const SizedBox(width: 8),
                                          Text(
                                            DateTimeUtils.formatMessageTimestamp(message.receivedAt!),
                                            style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (message.senderEmail != null &&
                                        message.senderEmail!.trim().isNotEmpty &&
                                        message.senderEmail!.trim().toLowerCase() != senderDisplay.toLowerCase())
                                      Text(
                                        message.senderEmail!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                                      ),
                                    if (!thread.isMultiMessage) ...[const SizedBox(height: 2), _EmailHeaderDetailsSection(message: message)],
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppLayout.spacingMd),
                          if (thread.isMultiMessage)
                            _ThreadMessagesAccordion(messages: thread.messages, expansionNotifier: expansionNotifier, readCachedBody: readCachedBody)
                          else
                            _MessageContentArea(message: message, readCachedBody: readCachedBody, showOfflineBadge: true),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppLayout.spacingSm),
                  Row(
                    children: [
                      Expanded(
                        child: _buildComposePillButton(
                          context: context,
                          sheetContext: sheetContext,
                          message: message,
                          mode: ComposeMode.reply,
                          tooltip: 'Reply',
                          label: 'Reply',
                          icon: const Icon(Icons.reply_outlined, size: 18),
                          readCachedBody: readCachedBody,
                        ),
                      ),
                      const SizedBox(width: AppLayout.spacingXs),
                      Expanded(
                        child: _buildComposePillButton(
                          context: context,
                          sheetContext: sheetContext,
                          message: message,
                          mode: ComposeMode.forward,
                          tooltip: 'Forward',
                          label: 'Forward',
                          icon: const Icon(Icons.forward_outlined, size: 18),
                          readCachedBody: readCachedBody,
                        ),
                      ),
                      const SizedBox(width: AppLayout.spacingXs),
                      Tooltip(
                        message: 'Reply All',
                        child: IconButton.outlined(
                          onPressed: () => _openComposeForMessage(
                            context: context,
                            sheetContext: sheetContext,
                            message: message,
                            mode: ComposeMode.replyAll,
                            readCachedBody: readCachedBody,
                          ),
                          icon: const Icon(Icons.reply_all_outlined, size: 18),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ).whenComplete(expansionNotifier.dispose);
  }

  static Future<void> _openComposeForMessage({
    required BuildContext context,
    required BuildContext sheetContext,
    required CachedEmailMessage message,
    required ComposeMode mode,
    Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody,
  }) async {
    final navigator = Navigator.of(context);
    Navigator.of(sheetContext).pop();
    final reference = await _buildComposeReference(message, readCachedBody: readCachedBody);
    navigator.pushNamed(
      AppRoutes.compose,
      arguments: ComposeScreenArgs(mode: mode, reference: reference, initialAccountId: message.accountId),
    );
  }

  static Widget _buildComposePillButton({
    required BuildContext context,
    required BuildContext sheetContext,
    required CachedEmailMessage message,
    required ComposeMode mode,
    required String tooltip,
    required String label,
    required Widget icon,
    Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody,
  }) {
    return Tooltip(
      message: tooltip,
      child: FilledButton.tonalIcon(
        onPressed: () =>
            _openComposeForMessage(context: context, sheetContext: sheetContext, message: message, mode: mode, readCachedBody: readCachedBody),
        style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10)),
        icon: icon,
        label: Text(label),
      ),
    );
  }

  static IconButton _buildBulkActionButton({
    required BuildContext sheetContext,
    required String tooltip,
    required Widget icon,
    required EmailBulkAction action,
    required EmailThread thread,
    required CachedEmailMessage message,
    void Function(List<CachedEmailMessage> messages, EmailBulkAction action)? onThreadAction,
    void Function(CachedEmailMessage message, EmailBulkAction action)? onSingleAction,
  }) {
    return IconButton(
      tooltip: tooltip,
      icon: icon,
      onPressed: () {
        Navigator.of(sheetContext).pop();
        if (onThreadAction != null) {
          onThreadAction(thread.messages, action);
        } else if (onSingleAction != null) {
          onSingleAction(message, action);
        }
      },
    );
  }

  static Future<EmailMessageReference> _buildComposeReference(
    CachedEmailMessage message, {
    Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody,
  }) async {
    final cached = await readCachedBody?.call(message);
    final rawPlain = cached?.plainTextBody?.trim();
    final hasCachedBody = (rawPlain != null && rawPlain.isNotEmpty) || (cached?.htmlBody != null && cached!.htmlBody!.trim().isNotEmpty);
    final originalText = hasCachedBody
        ? EmailBodyFormatter.parse(plainText: rawPlain, html: cached?.htmlBody).mainBody
        : EmailBodyFormatter.parse(plainText: message.preview).mainBody;

    final senderEmail = message.senderEmail?.trim();
    final originalSender = (senderEmail != null && senderEmail.isNotEmpty)
        ? EmailRecipient(emailAddress: senderEmail, displayName: message.senderName)
        : null;

    EmailRecipient mapParticipant(EmailParticipant p) => EmailRecipient(emailAddress: p.emailAddress, displayName: p.displayName);

    final originalAttachments = (cached?.attachments ?? const <EmailAttachmentMeta>[])
        .map(
          (a) => EmailAttachment(
            id: 'att_${a.fileName.hashCode}_${a.sizeBytes ?? 0}',
            fileName: a.fileName,
            mimeType: a.mimeType,
            sizeBytes: a.sizeBytes ?? 0,
            bytes: a.bytes,
          ),
        )
        .toList(growable: false);

    return EmailMessageReference(
      originalAccountId: message.accountId,
      originalMessageKey: message.messageKey,
      originalMessageId: message.messageId,
      inReplyTo: message.inReplyTo,
      references: message.references,
      originalSubject: message.subject,
      originalSender: originalSender,
      originalReplyTo: message.replyTo.map(mapParticipant).toList(growable: false),
      originalTo: message.to.map(mapParticipant).toList(growable: false),
      originalCc: message.cc.map(mapParticipant).toList(growable: false),
      originalSentAt: message.receivedAt,
      originalPlainText: originalText,
      originalHtmlBody: cached?.htmlBody,
      originalAttachments: originalAttachments,
    );
  }
}

class _EmailHeaderDetailsSection extends StatefulWidget {
  const _EmailHeaderDetailsSection({required this.message});

  final CachedEmailMessage message;

  @override
  State<_EmailHeaderDetailsSection> createState() => _EmailHeaderDetailsSectionState();
}

class _EmailHeaderDetailsSectionState extends State<_EmailHeaderDetailsSection> {
  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _expanded.dispose();
    super.dispose();
  }

  String _recipientSummary(CachedEmailMessage msg) {
    final all = <EmailParticipant>[...msg.to, ...msg.cc];
    if (all.isEmpty) {
      return msg.recipientsText.trim().isNotEmpty ? 'to ${msg.recipientsText.trim()}' : 'Details';
    }
    final first = all.first;
    final label = first.emailAddress.toLowerCase() == msg.accountEmail.toLowerCase()
        ? 'me'
        : ((first.displayName != null && first.displayName!.trim().isNotEmpty) ? first.displayName!.trim() : first.emailAddress);
    if (all.length == 1) return 'to $label';
    return 'to $label, +${all.length - 1}';
  }

  String _formatParticipants(List<EmailParticipant> participants) {
    return participants.map((p) => p.formatted).join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final msg = widget.message;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final rawName = msg.senderName?.trim() ?? '';
    final rawEmail = msg.senderEmail?.trim() ?? '';
    final fromValue = rawEmail.isEmpty
        ? (rawName.isEmpty ? '' : rawName)
        : (rawName.isEmpty || rawName.toLowerCase() == rawEmail.toLowerCase() ? rawEmail : '$rawName <$rawEmail>');
    final fallbackRecipients = msg.to.isEmpty && msg.recipientsText.trim().isNotEmpty
        ? QuotedHistoryParser.parseRecipientList(msg.recipientsText)
        : const <EmailParticipant>[];
    final toValue = msg.to.isNotEmpty
        ? _formatParticipants(msg.to)
        : (fallbackRecipients.isNotEmpty ? _formatParticipants(fallbackRecipients) : msg.recipientsText.trim());

    return ValueListenableBuilder<bool>(
      valueListenable: _expanded,
      builder: (context, isExpanded, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(AppLayout.radiusSm),
              onTap: () => _expanded.value = !isExpanded,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        _recipientSummary(msg),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(width: 2),
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 180),
                      child: Icon(Icons.keyboard_arrow_down, size: 18, color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            AnimatedExpandable(
              isExpanded: isExpanded,
              child: Container(
                margin: const EdgeInsets.only(top: AppLayout.spacingXs),
                padding: const EdgeInsets.all(AppLayout.spacingSm),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppLayout.radiusMd),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (fromValue.isNotEmpty) _HeaderDetailRow(label: 'From', value: fromValue, activeAccountId: msg.accountId, linkify: true),
                    if (msg.replyTo.isNotEmpty)
                      _HeaderDetailRow(label: 'Reply-To', value: _formatParticipants(msg.replyTo), activeAccountId: msg.accountId, linkify: true),
                    if (toValue.isNotEmpty) _HeaderDetailRow(label: 'To', value: toValue, activeAccountId: msg.accountId, linkify: true),
                    if (msg.cc.isNotEmpty)
                      _HeaderDetailRow(label: 'Cc', value: _formatParticipants(msg.cc), activeAccountId: msg.accountId, linkify: true),
                    if (msg.bcc.isNotEmpty)
                      _HeaderDetailRow(label: 'Bcc', value: _formatParticipants(msg.bcc), activeAccountId: msg.accountId, linkify: true),
                    if (msg.receivedAt != null)
                      _HeaderDetailRow(label: 'Date', value: DateTimeUtils.formatFullDateTime(msg.receivedAt!), activeAccountId: msg.accountId),
                    if (msg.subject.trim().isNotEmpty) _HeaderDetailRow(label: 'Subject', value: msg.subject, activeAccountId: msg.accountId),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _HeaderDetailRow extends StatelessWidget {
  const _HeaderDetailRow({required this.label, required this.value, required this.activeAccountId, this.linkify = false});

  final String label;
  final String value;
  final String activeAccountId;
  final bool linkify;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final valueStyle = theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurface);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: AppLayout.spacingXs),
          Expanded(
            child: linkify ? _LinkifiedEmailText(text: value, style: valueStyle, activeAccountId: activeAccountId) : Text(value, style: valueStyle),
          ),
        ],
      ),
    );
  }
}

class _FormattedMessageBody extends StatefulWidget {
  const _FormattedMessageBody({required this.parts, this.activeAccountId});

  final EmailBodyParts parts;
  final String? activeAccountId;

  @override
  State<_FormattedMessageBody> createState() => _FormattedMessageBodyState();
}

class _FormattedMessageBodyState extends State<_FormattedMessageBody> {
  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(false);
  final GlobalKey _quoteContentKey = GlobalKey();

  @override
  void dispose() {
    _expanded.dispose();
    super.dispose();
  }

  void _toggleExpanded(bool current) {
    final next = !current;
    _expanded.value = next;
    if (next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _quoteContentKey.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 200), curve: Curves.easeOut, alignment: 0.2);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parts = widget.parts;
    final activeAccountId = widget.activeAccountId;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final historyEntries = parts.hasQuote
        ? QuotedHistoryParser.parse(parts.quotedBody ?? '', initialAttribution: parts.quotedHeader)
        : const <QuotedHistoryEntry>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parts.mainBody.isNotEmpty)
          _LinkifiedEmailText(text: parts.mainBody, style: theme.textTheme.bodyMedium?.copyWith(height: 1.45), activeAccountId: activeAccountId),
        if (parts.hasQuote)
          ValueListenableBuilder<bool>(
            valueListenable: _expanded,
            builder: (context, isExpanded, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: AppLayout.spacingSm),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _toggleExpanded(isExpanded),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(color: colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(999)),
                      child: Icon(Icons.more_horiz, size: 16, color: colorScheme.onSurfaceVariant),
                    ),
                  ),
                  if (isExpanded) ...[
                    const SizedBox(height: AppLayout.spacingSm),
                    Container(
                      key: _quoteContentKey,
                      padding: const EdgeInsets.only(left: AppLayout.spacingSm),
                      decoration: BoxDecoration(
                        border: Border(left: BorderSide(color: colorScheme.outlineVariant, width: 2.5)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (historyEntries.isNotEmpty)
                            for (var i = 0; i < historyEntries.length; i++) ...[
                              if (historyEntries[i].hasHeader) _QuotedHeaderCard(entry: historyEntries[i], activeAccountId: activeAccountId ?? ''),
                              if (historyEntries[i].body.isNotEmpty) ...[
                                if (historyEntries[i].hasHeader) const SizedBox(height: 6),
                                _LinkifiedEmailText(
                                  text: historyEntries[i].body,
                                  style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.4),
                                  activeAccountId: activeAccountId,
                                ),
                              ],
                              if (i < historyEntries.length - 1) const SizedBox(height: AppLayout.spacingSm),
                            ]
                          else ...[
                            if (parts.quotedHeader != null && parts.quotedHeader!.isNotEmpty) ...[
                              _LinkifiedEmailText(
                                text: parts.quotedHeader!,
                                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                                activeAccountId: activeAccountId,
                              ),
                              const SizedBox(height: 6),
                            ],
                            if (parts.quotedBody != null && parts.quotedBody!.isNotEmpty)
                              _LinkifiedEmailText(
                                text: parts.quotedBody!,
                                style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant, height: 1.4),
                                activeAccountId: activeAccountId,
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }
}

class _QuotedHeaderCard extends StatefulWidget {
  const _QuotedHeaderCard({required this.entry, required this.activeAccountId});

  final QuotedHistoryEntry entry;
  final String activeAccountId;

  @override
  State<_QuotedHeaderCard> createState() => _QuotedHeaderCardState();
}

class _QuotedHeaderCardState extends State<_QuotedHeaderCard> {
  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(true);

  @override
  void dispose() {
    _expanded.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.entry;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final senderSummary = (h.senderName != null && h.senderName!.isNotEmpty)
        ? h.senderName!
        : (h.senderEmail ?? h.from ?? h.subject ?? 'Quoted message');
    final fromDisplay =
        h.from ?? ((h.senderName != null && h.senderEmail != null) ? '${h.senderName} <${h.senderEmail}>' : (h.senderEmail ?? h.senderName));
    final toValue = h.to.map((p) => p.formatted).join('\n');
    final ccValue = h.cc.map((p) => p.formatted).join('\n');

    return ValueListenableBuilder<bool>(
      valueListenable: _expanded,
      builder: (context, isExpanded, _) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingSm, vertical: AppLayout.spacingXs),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(AppLayout.radiusMd),
            border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(AppLayout.radiusSm),
                onTap: () => _expanded.value = !isExpanded,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          senderSummary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurface, fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (h.sent != null && h.sent!.isNotEmpty) ...[
                        const SizedBox(width: AppLayout.spacingXs),
                        Flexible(
                          child: Text(
                            h.sent!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                      const SizedBox(width: 2),
                      AnimatedRotation(
                        turns: isExpanded ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(Icons.keyboard_arrow_down, size: 16, color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              AnimatedExpandable(
                isExpanded: isExpanded,
                child: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (fromDisplay != null && fromDisplay.isNotEmpty)
                        _HeaderDetailRow(label: 'From', value: fromDisplay, activeAccountId: widget.activeAccountId, linkify: true),
                      if (h.sent != null && h.sent!.isNotEmpty)
                        _HeaderDetailRow(label: 'Sent', value: h.sent!, activeAccountId: widget.activeAccountId),
                      if (toValue.isNotEmpty) _HeaderDetailRow(label: 'To', value: toValue, activeAccountId: widget.activeAccountId, linkify: true),
                      if (ccValue.isNotEmpty) _HeaderDetailRow(label: 'Cc', value: ccValue, activeAccountId: widget.activeAccountId, linkify: true),
                      if (h.subject != null && h.subject!.isNotEmpty)
                        _HeaderDetailRow(label: 'Subject', value: h.subject!, activeAccountId: widget.activeAccountId),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LinkifiedEmailText extends StatefulWidget {
  const _LinkifiedEmailText({required this.text, this.style, this.activeAccountId});

  final String text;
  final TextStyle? style;
  final String? activeAccountId;

  @override
  State<_LinkifiedEmailText> createState() => _LinkifiedEmailTextState();
}

class _LinkifiedEmailTextState extends State<_LinkifiedEmailText> {
  static final RegExp _tokenRegex = RegExp(
    r'<([^<>\s]+@[^<>\s]+\.[^<>\s]+)>|'
    r'([A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,})|'
    r'<(https?://[^>\s]+)>|'
    r'(https?://[^\s<>]+)',
    caseSensitive: false,
  );

  static final RegExp _trailingPunctRegex = RegExp(r'[.,;:!?)\]]+$');

  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  void _clearRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  Widget build(BuildContext context) {
    _clearRecognizers();
    final colorScheme = Theme.of(context).colorScheme;
    final linkStyle = (widget.style ?? const TextStyle()).copyWith(
      color: colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: colorScheme.primary,
    );

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final match in _tokenRegex.allMatches(widget.text)) {
      if (match.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      }

      final bracketEmail = match.group(1);
      final plainEmail = match.group(2);
      final bracketUrl = match.group(3);
      final plainUrl = match.group(4);
      final email = bracketEmail ?? plainEmail;
      final rawUrl = bracketUrl ?? plainUrl;

      if (email != null) {
        final recognizer = TapGestureRecognizer()..onTap = () => _showEmailProfileSheet(context, email, activeAccountId: widget.activeAccountId);
        _recognizers.add(recognizer);
        if (bracketEmail != null) {
          spans.add(const TextSpan(text: '<'));
          spans.add(TextSpan(text: email, style: linkStyle, recognizer: recognizer));
          spans.add(const TextSpan(text: '>'));
        } else {
          spans.add(TextSpan(text: email, style: linkStyle, recognizer: recognizer));
        }
      } else if (rawUrl != null) {
        var cleanUrl = rawUrl;
        var trailing = '';
        if (plainUrl != null) {
          final punctMatch = _trailingPunctRegex.firstMatch(rawUrl);
          if (punctMatch != null) {
            cleanUrl = rawUrl.substring(0, punctMatch.start);
            trailing = punctMatch.group(0)!;
          }
        }
        final recognizer = TapGestureRecognizer()
          ..onTap = () {
            Clipboard.setData(ClipboardData(text: cleanUrl));
            AppSnackBar.showSuccess(context, message: 'Link copied: $cleanUrl');
          };
        _recognizers.add(recognizer);
        if (bracketUrl != null) {
          spans.add(const TextSpan(text: '<'));
          spans.add(TextSpan(text: cleanUrl, style: linkStyle, recognizer: recognizer));
          spans.add(const TextSpan(text: '>'));
        } else {
          spans.add(TextSpan(text: cleanUrl, style: linkStyle, recognizer: recognizer));
          if (trailing.isNotEmpty) {
            spans.add(TextSpan(text: trailing));
          }
        }
      }

      cursor = match.end;
    }

    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }

    if (spans.isEmpty) {
      return Text(widget.text, style: widget.style);
    }

    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

@immutable
class _ThreadExpansionState {
  const _ThreadExpansionState({this.expandedMessageKey});

  final String? expandedMessageKey;

  bool isExpanded(CachedEmailMessage message) => expandedMessageKey == message.globalUniqueKey;

  _ThreadExpansionState toggle(CachedEmailMessage message) {
    final key = message.globalUniqueKey;
    final isClosing = expandedMessageKey == key;
    return copyWith(expandedMessageKey: key, clearExpanded: isClosing);
  }

  _ThreadExpansionState copyWith({String? expandedMessageKey, bool clearExpanded = false}) {
    return _ThreadExpansionState(expandedMessageKey: clearExpanded ? null : (expandedMessageKey ?? this.expandedMessageKey));
  }
}

class _ThreadMessagesAccordion extends StatelessWidget {
  const _ThreadMessagesAccordion({required this.messages, required this.expansionNotifier, this.readCachedBody});

  final List<CachedEmailMessage> messages;
  final ValueNotifier<_ThreadExpansionState> expansionNotifier;
  final Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<_ThreadExpansionState>(
      valueListenable: expansionNotifier,
      builder: (context, expansionState, _) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < messages.length; i++) ...[
              _ThreadMessageCard(
                message: messages[i],
                isExpanded: expansionState.isExpanded(messages[i]),
                onToggle: () => expansionNotifier.value = expansionState.toggle(messages[i]),
                readCachedBody: readCachedBody,
              ),
              if (i < messages.length - 1) const SizedBox(height: AppLayout.spacingXs),
            ],
          ],
        );
      },
    );
  }
}

class _ThreadMessageCard extends StatelessWidget {
  const _ThreadMessageCard({required this.message, required this.isExpanded, required this.onToggle, this.readCachedBody});

  final CachedEmailMessage message;
  final bool isExpanded;
  final VoidCallback onToggle;
  final Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final summary = EmailBodyFormatter.parse(plainText: message.preview).mainBody;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppLayout.radiusMd),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(AppLayout.spacingSm),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          message.displaySender,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (!isExpanded && summary.isNotEmpty)
                          Text(
                            summary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                  if (message.receivedAt != null) ...[
                    const SizedBox(width: AppLayout.spacingSm),
                    Text(
                      DateTimeUtils.formatMessageTimestamp(message.receivedAt!),
                      style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                  const SizedBox(width: 4),
                  AnimatedRotation(
                    turns: isExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Icon(Icons.expand_more, size: 18, color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          AnimatedExpandable(
            isExpanded: isExpanded,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppLayout.spacingSm, 0, AppLayout.spacingSm, AppLayout.spacingSm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _EmailHeaderDetailsSection(message: message),
                  const SizedBox(height: AppLayout.spacingSm),
                  _MessageContentArea(message: message, readCachedBody: readCachedBody, showOfflineBadge: false),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

void _showEmailProfileSheet(BuildContext context, String email, {String? activeAccountId}) {
  final theme = Theme.of(context);
  final colorScheme = theme.colorScheme;
  final initial = email.trim().isEmpty ? '?' : email.trim()[0].toUpperCase();

  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, 0, AppLayout.spacingMd, AppLayout.spacingMd),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: colorScheme.primaryContainer,
                    foregroundColor: colorScheme.primary,
                    child: Text(initial, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: AppLayout.spacingSm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          email.split('@').first,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          email,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppLayout.spacingMd),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        final now = DateTime.now().toUtc();
                        Navigator.of(context).pushNamed(
                          AppRoutes.compose,
                          arguments: ComposeScreenArgs(
                            initialAccountId: activeAccountId,
                            initialDraft: EmailDraft(
                              id: 'draft_${now.microsecondsSinceEpoch}',
                              accountId: activeAccountId ?? '',
                              to: [EmailRecipient(emailAddress: email)],
                              createdAt: now,
                              updatedAt: now,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.mail_outline),
                      label: const Text('Send Email'),
                    ),
                  ),
                  const SizedBox(width: AppLayout.spacingSm),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: email));
                        Navigator.of(sheetContext).pop();
                        AppSnackBar.showSuccess(context, message: 'Email copied to clipboard.');
                      },
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

void _openImagePreview(BuildContext context, {required String title, Uint8List? bytes, String? imageUrl, EmailAttachmentMeta? attachment}) {
  showAttachmentImagePreview(
    context,
    title: title,
    bytes: bytes,
    imageUrl: imageUrl,
    mimeType: attachment?.mimeType,
    sizeBytes: attachment?.sizeBytes,
    dispositionLabel: attachment == null ? null : (attachment.isInline ? 'Inline' : 'Attachment'),
    copyName: attachment?.fileName,
  );
}

class _MessageContentArea extends StatelessWidget {
  const _MessageContentArea({required this.message, required this.readCachedBody, required this.showOfflineBadge});

  final CachedEmailMessage message;
  final Future<CachedEmailBody?> Function(CachedEmailMessage message)? readCachedBody;
  final bool showOfflineBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return FutureBuilder<CachedEmailBody?>(
      future: readCachedBody?.call(message),
      builder: (context, snapshot) {
        final cached = snapshot.data;
        final rawHtml = cached?.htmlBody?.trim();
        final rawPlain = cached?.plainTextBody?.trim();
        final hasHtml = rawHtml != null && rawHtml.isNotEmpty;
        final hasPlain = rawPlain != null && rawPlain.isNotEmpty;

        // Only fall back to truncated preview when neither cached body exists.
        final bodyParts = hasHtml ? null : EmailBodyFormatter.parse(plainText: hasPlain ? rawPlain : message.preview);

        final bodyWidget = hasHtml
            ? HtmlEmailBody(
                html: rawHtml,
                attachments: cached?.attachments ?? const <EmailAttachmentMeta>[],
                onEmailTap: (email) => _showEmailProfileSheet(context, email, activeAccountId: message.accountId),
                onImageTap: ({required title, bytes, imageUrl, attachment}) =>
                    _openImagePreview(context, title: title, bytes: bytes, imageUrl: imageUrl, attachment: attachment),
              )
            : ((bodyParts!.mainBody.isNotEmpty || bodyParts.hasQuote)
                  ? _FormattedMessageBody(parts: bodyParts, activeAccountId: message.accountId)
                  : null);

        final isCachedOffline = cached != null && (cached.hasBody || cached.attachments.isNotEmpty);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showOfflineBadge && !isCachedOffline && snapshot.connectionState == ConnectionState.done)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Full body not downloaded yet', style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant)),
              ),
            ?bodyWidget,
            _AttachmentsSection(
              attachments: cached?.attachments ?? const <EmailAttachmentMeta>[],
              fallbackAttachmentNames: message.attachmentNamesText,
              htmlBody: cached?.htmlBody,
              htmlRenderedInline: hasHtml,
            ),
          ],
        );
      },
    );
  }
}

class _AttachmentsSection extends StatelessWidget {
  const _AttachmentsSection({required this.attachments, required this.fallbackAttachmentNames, this.htmlBody, this.htmlRenderedInline = false});

  final List<EmailAttachmentMeta> attachments;
  final String fallbackAttachmentNames;
  final String? htmlBody;
  final bool htmlRenderedInline;

  static final RegExp _imgSrcRegex = RegExp(r'''<img[^>]+src=["'](https?://[^"']+)["']''', caseSensitive: false);

  List<String> _extractNetworkImages() {
    // HtmlEmailBody already renders <img src="https://..."> when
    // htmlRenderedInline is true; avoid duplicating remote body images below.
    if (htmlRenderedInline) return const <String>[];
    final html = htmlBody;
    if (html == null || html.isEmpty) return const <String>[];
    final seen = <String>{};
    final urls = <String>[];
    for (final match in _imgSrcRegex.allMatches(html)) {
      final url = match.group(1)?.trim();
      if (url != null && url.isNotEmpty && seen.add(url)) {
        urls.add(url);
      }
    }
    return urls;
  }

  List<EmailAttachmentMeta> _effectiveAttachments() {
    if (attachments.isNotEmpty) return attachments;
    if (fallbackAttachmentNames.trim().isEmpty) {
      return const <EmailAttachmentMeta>[];
    }
    return fallbackAttachmentNames
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .map((name) => EmailAttachmentMeta(fileName: name, mimeType: _inferMime(name)))
        .toList(growable: false);
  }

  static String _inferMime(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    return 'application/octet-stream';
  }

  static String _formatSize(int? bytes) => formatAttachmentSize(bytes);

  static IconData _iconFor(EmailAttachmentMeta item) => iconForAttachmentMime(item.mimeType);

  void _showAttachmentInfo(BuildContext context, EmailAttachmentMeta item) {
    showAttachmentDetailsSheet(
      context,
      fileName: item.fileName,
      mimeType: item.mimeType,
      sizeBytes: item.sizeBytes,
      dispositionLabel: item.isInline ? 'Inline' : 'Attachment',
    );
  }

  Widget _buildMimeSizeRow(ThemeData theme, ColorScheme colorScheme, EmailAttachmentMeta item) {
    final sizeText = _formatSize(item.sizeBytes);
    final labelStyle = theme.textTheme.labelSmall?.copyWith(fontSize: 10, color: colorScheme.onSurfaceVariant);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(item.mimeType, maxLines: 1, overflow: TextOverflow.ellipsis, style: labelStyle),
        ),
        if (sizeText.isNotEmpty) ...[Text(' • ', style: labelStyle), Text(sizeText, style: labelStyle)],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _effectiveAttachments();
    // Image attachments with decoded bytes render ONCE as unified Gmail-style
    // preview cards (image banner + footer with icon/name/MIME/size); all other
    // attachments render ONCE below as compact file cards.
    final visualImageItems = items.where((item) => item.isImage && item.bytes != null).toList(growable: false);
    final visualSet = visualImageItems.toSet();
    final chipItems = items.where((item) => !visualSet.contains(item)).toList(growable: false);
    final networkImages = _extractNetworkImages();
    if (items.isEmpty && networkImages.isEmpty) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final totalPreviewImages = visualImageItems.length + networkImages.length;

    Widget buildGmailImageCard(EmailAttachmentMeta item, {double? width}) {
      return GestureDetector(
        onTap: () => _openImagePreview(context, title: item.fileName, bytes: item.bytes, attachment: item),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerLow,
            border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
            borderRadius: BorderRadius.circular(14),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 168,
                child: Image.memory(
                  item.bytes!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => Center(child: Icon(Icons.broken_image_outlined, color: colorScheme.onSurfaceVariant)),
                ),
              ),
              Container(
                color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.72),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Row(
                  children: [
                    const Icon(Icons.image, size: 20, color: Color(0xFFD93025)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            item.fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w500),
                          ),
                          _buildMimeSizeRow(theme, colorScheme, item),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(Icons.open_in_full_rounded, size: 16, color: colorScheme.onSurfaceVariant),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: AppLayout.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (visualImageItems.length == 1 && networkImages.isEmpty) ...[
            buildGmailImageCard(visualImageItems.first),
            if (chipItems.isNotEmpty) const SizedBox(height: AppLayout.spacingSm),
          ] else if (totalPreviewImages > 0) ...[
            SizedBox(
              height: visualImageItems.isNotEmpty ? 228 : 112,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: totalPreviewImages,
                separatorBuilder: (_, _) => const SizedBox(width: AppLayout.spacingSm),
                itemBuilder: (context, index) {
                  if (index < visualImageItems.length) {
                    return buildGmailImageCard(visualImageItems[index], width: 240);
                  }

                  final url = networkImages[index - visualImageItems.length];
                  return GestureDetector(
                    onTap: () => _openImagePreview(context, title: 'Image', imageUrl: url),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: 160,
                        decoration: BoxDecoration(
                          color: colorScheme.surfaceContainerLow,
                          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Image.network(
                          url,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, progress) {
                            if (progress == null) return child;
                            return const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)));
                          },
                          errorBuilder: (_, _, _) => Center(child: Icon(Icons.broken_image_outlined, color: colorScheme.onSurfaceVariant)),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (chipItems.isNotEmpty) const SizedBox(height: AppLayout.spacingSm),
          ],
          if (chipItems.isNotEmpty)
            Wrap(
              spacing: AppLayout.spacingXs,
              runSpacing: AppLayout.spacingXs,
              children: [
                for (final item in chipItems)
                  InkWell(
                    borderRadius: BorderRadius.circular(AppLayout.radiusMd),
                    onTap: () {
                      if (item.isImage && item.bytes != null) {
                        _openImagePreview(context, title: item.fileName, bytes: item.bytes, attachment: item);
                      } else {
                        _showAttachmentInfo(context, item);
                      }
                    },
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 220),
                      padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingSm, vertical: 6),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
                        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(_iconFor(item), size: 18, color: colorScheme.primary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  item.fileName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                _buildMimeSizeRow(theme, colorScheme, item),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
