import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/core/utils/date_time_utils.dart';
import 'package:mail_forge/core/utils/email_body_formatter.dart';
import 'package:mail_forge/core/validation/attachment_validator.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/accounts/presentation/providers/accounts_provider.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';
import 'package:mail_forge/features/compose/domain/entities/email_draft.dart';
import 'package:mail_forge/features/compose/domain/entities/email_message_reference.dart';
import 'package:mail_forge/features/compose/domain/services/reply_forward_builder.dart';
import 'package:mail_forge/features/compose/presentation/providers/compose_providers.dart';
import 'package:mail_forge/features/compose/presentation/widgets/recipient_chip_field.dart';
import 'package:mail_forge/features/inbox/presentation/widgets/html_email_body.dart';

/// Arguments passed when opening [ComposeScreen].
class ComposeScreenArgs {
  const ComposeScreenArgs({this.mode = ComposeMode.newMessage, this.initialDraft, this.reference, this.initialAccountId});

  final ComposeMode mode;
  final EmailDraft? initialDraft;
  final EmailMessageReference? reference;
  final String? initialAccountId;
}

final _composeTextControllerProvider = Provider.autoDispose.family<TextEditingController, String>((ref, key) {
  final controller = TextEditingController();
  ref.onDispose(controller.dispose);
  return controller;
});

final _composeInitializedProvider = NotifierProvider.autoDispose<_ComposeInitFlag, bool>(_ComposeInitFlag.new);

class _ComposeInitFlag extends Notifier<bool> {
  @override
  bool build() => false;

  void markInitialized() => state = true;
}

/// Original MailForge Compose screen supporting New, Reply, Reply All, Forward,
/// debounced draft autosave, attachments, and SMTP sending (zero `setState()`).
class ComposeScreen extends ConsumerWidget {
  const ComposeScreen({super.key, this.args = const ComposeScreenArgs()});

  final ComposeScreenArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider).value ?? const <EmailAccount>[];
    final composeState = ref.watch(composeNotifierProvider);
    final notifier = ref.read(composeNotifierProvider.notifier);

    final toController = ref.watch(_composeTextControllerProvider('to'));
    final ccController = ref.watch(_composeTextControllerProvider('cc'));
    final bccController = ref.watch(_composeTextControllerProvider('bcc'));
    final subjectController = ref.watch(_composeTextControllerProvider('subject'));
    final bodyController = ref.watch(_composeTextControllerProvider('body'));

    final isInitialized = ref.watch(_composeInitializedProvider);
    if (!isInitialized && accounts.isNotEmpty) {
      Future.microtask(() {
        if (ref.read(_composeInitializedProvider)) return;
        ref.read(_composeInitializedProvider.notifier).markInitialized();

        final initialAccount = _resolveInitialAccount(accounts);
        if (args.initialDraft != null) {
          notifier.initializeFromDraft(args.initialDraft!);
        } else if (args.mode != ComposeMode.newMessage && args.reference != null) {
          notifier.initializeReplyOrForward(account: initialAccount, mode: args.mode, reference: args.reference!);
        } else {
          notifier.initializeNew(initialAccount);
        }

        final initializedDraft = ref.read(composeNotifierProvider).draft;
        subjectController.text = initializedDraft.subject;
        bodyController.text = initializedDraft.plainTextBody;
      });
    }

    if (accounts.isEmpty) {
      return AppScaffold(
        title: 'Compose',
        body: AppCard(
          child: NoDataWidget(
            icon: Icons.mail_outline,
            title: 'No email account connected',
            subtitle: 'Connect an email account before composing a message.',
            actionLabel: 'Back',
            onAction: () => Navigator.of(context).maybePop(),
          ),
        ),
      );
    }

    final activeAccount = accounts.firstWhere((a) => a.id == composeState.draft.accountId, orElse: () => _resolveInitialAccount(accounts));

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || ref.read(composeNotifierProvider).isSending) return;
        await notifier.flushDraftNow();
        if (context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: CustomLoaderOverlay(
        isLoading: composeState.isSending,
        message: 'Sending email...',
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Save draft & close',
              onPressed: composeState.isSending
                  ? null
                  : () async {
                      await notifier.flushDraftNow();
                      if (context.mounted) {
                        Navigator.of(context).pop();
                      }
                    },
            ),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_titleForMode(composeState.draft.mode)),
                if (composeState.draftStatusMessage != null)
                  Text(composeState.draftStatusMessage!, style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant)),
              ],
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.attach_file),
                tooltip: 'Attach files',
                onPressed: composeState.isSending ? null : () => _pickAttachments(context, notifier, activeAccount.providerInfo.providerId),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Discard draft',
                onPressed: composeState.isSending ? null : () => _confirmDiscardDraft(context, notifier),
              ),
              Padding(
                padding: const EdgeInsets.only(right: AppLayout.spacingSm),
                child: FilledButton.icon(
                  onPressed: composeState.isSending
                      ? null
                      : () => _handleSend(context, ref, notifier, activeAccount, toController, ccController, bccController),
                  icon: composeState.isSending ? const CustomLoader.inline(size: 16) : const Icon(Icons.send_rounded, size: 18),
                  label: Text(composeState.isSending ? 'Sending' : 'Send'),
                ),
              ),
            ],
            bottom: composeState.isSending
                ? PreferredSize(
                    preferredSize: const Size.fromHeight(3),
                    child: LinearProgressIndicator(value: composeState.sendProgress),
                  )
                : null,
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = AppLayout.isWideViewport(constraints.maxWidth);
                final padding = isWide ? AppLayout.pagePaddingWide : AppLayout.pagePaddingMobile;

                return SingleChildScrollView(
                  padding: padding,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: AppLayout.maxContentWidth),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (composeState.errorMessage != null) ...[
                            _ComposeErrorBanner(message: composeState.errorMessage!),
                            const SizedBox(height: AppLayout.spacingMd),
                          ],
                          DropdownButtonFormField<String>(
                            initialValue: activeAccount.id,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'From', prefixIcon: Icon(Icons.account_circle_outlined)),
                            items: accounts
                                .map((a) {
                                  final label = a.displayName.trim().toLowerCase() == a.emailAddress.trim().toLowerCase()
                                      ? a.emailAddress
                                      : '${a.displayName} <${a.emailAddress}>';
                                  return DropdownMenuItem<String>(
                                    value: a.id,
                                    child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
                                  );
                                })
                                .toList(growable: false),
                            onChanged: composeState.isSending
                                ? null
                                : (id) {
                                    if (id == null) return;
                                    final selected = accounts.firstWhere((a) => a.id == id);
                                    notifier.switchFromAccount(selected);
                                  },
                          ),
                          const SizedBox(height: AppLayout.spacingMd),
                          RecipientChipField(
                            label: 'To',
                            recipients: composeState.draft.to,
                            controller: toController,
                            onAddRecipient: (raw) => notifier.addRecipient(field: RecipientField.to, rawInput: raw),
                            onRemoveRecipient: (r) => notifier.removeRecipient(field: RecipientField.to, recipient: r),
                            trailing: TextButton.icon(
                              onPressed: notifier.toggleCcBcc,
                              icon: AnimatedRotation(
                                turns: composeState.isCcBccExpanded ? 0.5 : 0,
                                duration: const Duration(milliseconds: 180),
                                child: const Icon(Icons.expand_more, size: 18),
                              ),
                              label: const Text('CC / BCC'),
                            ),
                          ),
                          AnimatedExpandable(
                            isExpanded: composeState.isCcBccExpanded,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: AppLayout.spacingMd),
                                RecipientChipField(
                                  label: 'CC',
                                  recipients: composeState.draft.cc,
                                  controller: ccController,
                                  onAddRecipient: (raw) => notifier.addRecipient(field: RecipientField.cc, rawInput: raw),
                                  onRemoveRecipient: (r) => notifier.removeRecipient(field: RecipientField.cc, recipient: r),
                                ),
                                const SizedBox(height: AppLayout.spacingMd),
                                RecipientChipField(
                                  label: 'BCC',
                                  recipients: composeState.draft.bcc,
                                  controller: bccController,
                                  onAddRecipient: (raw) => notifier.addRecipient(field: RecipientField.bcc, rawInput: raw),
                                  onRemoveRecipient: (r) => notifier.removeRecipient(field: RecipientField.bcc, recipient: r),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppLayout.spacingMd),
                          TextField(
                            controller: subjectController,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(labelText: 'Subject', hintText: 'Enter subject'),
                            onChanged: notifier.updateSubject,
                          ),
                          const SizedBox(height: AppLayout.spacingMd),
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: AppLayout.spacingXs,
                                  runSpacing: AppLayout.spacingXs,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    ChoiceChip(
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      label: const Text('Plain Text'),
                                      selected: !composeState.draft.isHtmlEnabled,
                                      onSelected: (_) => notifier.toggleHtmlMode(false),
                                    ),
                                    ChoiceChip(
                                      visualDensity: VisualDensity.compact,
                                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      label: const Text('HTML + Plain'),
                                      selected: composeState.draft.isHtmlEnabled,
                                      onSelected: (_) => notifier.toggleHtmlMode(true),
                                    ),
                                  ],
                                ),
                              ),
                              if (composeState.draft.isHtmlEnabled)
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  avatar: Icon(Icons.visibility_outlined, size: 16, color: colorScheme.primary),
                                  label: const Text('Preview'),
                                  tooltip: 'Preview HTML email',
                                  onPressed: () => _openHtmlPreviewSheet(context, account: activeAccount, draft: composeState.draft),
                                ),
                            ],
                          ),
                          const SizedBox(height: AppLayout.spacingSm),
                          TextField(
                            controller: bodyController,
                            minLines: 8,
                            maxLines: null,
                            style: theme.textTheme.labelLarge,
                            keyboardType: TextInputType.multiline,
                            decoration: InputDecoration(
                              hintText: _bodyHintForMode(composeState.draft.mode, isHtmlEnabled: composeState.draft.isHtmlEnabled),
                              alignLabelWithHint: true,
                            ),
                            onChanged: notifier.updateBody,
                          ),
                          if (composeState.draft.reference != null && composeState.draft.mode != ComposeMode.newMessage) ...[
                            const SizedBox(height: AppLayout.spacingMd),
                            _QuotedReferenceSection(
                              mode: composeState.draft.mode,
                              reference: composeState.draft.reference!,
                              included: composeState.draft.includeQuotedMessage,
                              onToggleInclude: composeState.isSending ? null : notifier.toggleIncludeQuotedMessage,
                            ),
                          ],
                          if (composeState.draft.attachments.isNotEmpty) ...[
                            const SizedBox(height: AppLayout.spacingMd),
                            SectionHeader(title: 'Attachments (${composeState.draft.attachments.length})'),
                            const SizedBox(height: AppLayout.spacingSm),
                            for (final attachment in composeState.draft.attachments) ...[
                              _AttachmentTile(
                                attachment: attachment,
                                onRemove: composeState.isSending ? null : () => notifier.removeAttachment(attachment.id),
                              ),
                              const SizedBox(height: AppLayout.spacingXs),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  EmailAccount _resolveInitialAccount(List<EmailAccount> accounts) {
    if (args.initialAccountId != null) {
      for (final a in accounts) {
        if (a.id == args.initialAccountId) return a;
      }
    }
    for (final a in accounts) {
      if (a.isDefault) return a;
    }
    return accounts.first;
  }

  String _titleForMode(ComposeMode mode) {
    return switch (mode) {
      ComposeMode.newMessage => 'Compose',
      ComposeMode.reply => 'Reply',
      ComposeMode.replyAll => 'Reply All',
      ComposeMode.forward => 'Forward',
    };
  }

  String _bodyHintForMode(ComposeMode mode, {bool isHtmlEnabled = false}) {
    if (isHtmlEnabled) {
      return switch (mode) {
        ComposeMode.newMessage => 'Write message or HTML (<b>, <i>, <a>)...',
        ComposeMode.reply || ComposeMode.replyAll => 'Write reply or HTML (<b>, <i>, <a>)...',
        ComposeMode.forward => 'Add note or HTML (optional)...',
      };
    }
    return switch (mode) {
      ComposeMode.newMessage => 'Write your message...',
      ComposeMode.reply || ComposeMode.replyAll => 'Write your reply...',
      ComposeMode.forward => 'Add a note (optional)...',
    };
  }

  void _openHtmlPreviewSheet(BuildContext context, {required EmailAccount account, required EmailDraft draft}) {
    final outgoingHtml = ReplyForwardBuilder.composeOutgoingHtml(
      userHtml: draft.htmlBody ?? '<p></p>',
      mode: draft.mode,
      reference: draft.reference,
      includeQuotedMessage: draft.includeQuotedMessage,
    );
    final hasAnyBody = draft.plainTextBody.trim().isNotEmpty || (draft.reference != null && draft.includeQuotedMessage);

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;
        final subjectText = draft.subject.trim().isNotEmpty ? draft.subject.trim() : '(No subject)';
        final toSummary = draft.to.isEmpty ? 'No recipients yet' : draft.to.map((r) => r.formattedLabel).join(', ');

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, 0, AppLayout.spacingMd, AppLayout.spacingMd),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.visibility_outlined, size: 18, color: colorScheme.primary),
                      const SizedBox(width: AppLayout.spacingXs),
                      Text(
                        'HTML Preview',
                        style: theme.textTheme.labelMedium?.copyWith(color: colorScheme.primary, fontWeight: FontWeight.w600),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close preview',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ],
                  ),
                  Text(
                    subjectText,
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'From: ${account.displayName} <${account.emailAddress}>\nTo: $toSummary',
                    style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                  const Divider(height: AppLayout.spacingMd),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!hasAnyBody)
                            Text(
                              'Nothing typed yet. Write text or HTML tags to preview.',
                              style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
                            )
                          else
                            HtmlEmailBody(html: outgoingHtml),
                          if (draft.attachments.isNotEmpty) ...[
                            const SizedBox(height: AppLayout.spacingMd),
                            Wrap(
                              spacing: AppLayout.spacingXs,
                              runSpacing: AppLayout.spacingXs,
                              children: [
                                for (final att in draft.attachments)
                                  ActionChip(
                                    avatar: Icon(iconForAttachmentMime(att.mimeType), size: 16),
                                    label: Text(att.fileName),
                                    onPressed: () => _openComposeAttachmentDetails(sheetContext, att),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickAttachments(BuildContext context, ComposeNotifier notifier, String providerId) async {
    final files = await FilePicker.pickFiles();
    if (files.isEmpty) return;

    final picked = <EmailAttachment>[];
    for (final file in files) {
      final filePath = file.path;
      if (filePath == null) continue;
      final ioFile = File(filePath);
      final sizeBytes = ioFile.existsSync() ? ioFile.lengthSync() : 0;
      picked.add(
        EmailAttachment(
          id: 'att_${DateTime.now().microsecondsSinceEpoch}_${file.name}',
          fileName: file.name,
          mimeType: AttachmentValidator.inferMimeType(file.name),
          sizeBytes: sizeBytes,
          filePath: filePath,
        ),
      );
    }

    if (picked.isEmpty) return;
    final ok = notifier.addAttachments(picked, providerId: providerId);
    if (!ok && context.mounted) {
      AppSnackBar.showError(context, message: 'One or more attachments could not be added.');
    }
  }

  Future<void> _confirmDiscardDraft(BuildContext context, ComposeNotifier notifier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard draft?'),
        content: const Text('This will permanently delete the current draft.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Keep')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Discard')),
        ],
      ),
    );
    if (confirmed == true) {
      await notifier.deleteCurrentDraft();
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _handleSend(
    BuildContext context,
    WidgetRef ref,
    ComposeNotifier notifier,
    EmailAccount account,
    TextEditingController toController,
    TextEditingController ccController,
    TextEditingController bccController,
  ) async {
    if (toController.text.trim().isNotEmpty) {
      final ok = notifier.addRecipient(field: RecipientField.to, rawInput: toController.text.trim());
      if (ok) toController.clear();
    }
    if (ccController.text.trim().isNotEmpty) {
      final ok = notifier.addRecipient(field: RecipientField.cc, rawInput: ccController.text.trim());
      if (ok) ccController.clear();
    }
    if (bccController.text.trim().isNotEmpty) {
      final ok = notifier.addRecipient(field: RecipientField.bcc, rawInput: bccController.text.trim());
      if (ok) bccController.clear();
    }

    final draft = ref.read(composeNotifierProvider).draft;
    final recipients = <String>[
      ...draft.to.map((r) => r.emailAddress),
      ...draft.cc.map((r) => r.emailAddress),
      ...draft.bcc.map((r) => r.emailAddress),
    ];

    final sent = await notifier.send(account);
    if (!context.mounted) return;
    if (sent) {
      final targetLabel = recipients.isEmpty
          ? account.emailAddress
          : (recipients.length == 1 ? recipients.first : '${recipients.first} +${recipients.length - 1} more');
      AppSnackBar.showSuccess(context, message: 'Email sent to $targetLabel.');
      Navigator.of(context).pop();
    }
  }
}

class _ComposeErrorBanner extends StatelessWidget {
  const _ComposeErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppLayout.spacingSm),
      decoration: BoxDecoration(
        color: colorScheme.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppLayout.radiusMd),
        border: Border.all(color: colorScheme.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: colorScheme.error, size: 20),
          const SizedBox(width: AppLayout.spacingSm),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: colorScheme.onSurface)),
          ),
        ],
      ),
    );
  }
}

class _QuotedReferenceSection extends StatefulWidget {
  const _QuotedReferenceSection({required this.mode, required this.reference, required this.included, required this.onToggleInclude});

  final ComposeMode mode;
  final EmailMessageReference reference;
  final bool included;
  final ValueChanged<bool>? onToggleInclude;

  @override
  State<_QuotedReferenceSection> createState() => _QuotedReferenceSectionState();
}

class _QuotedReferenceSectionState extends State<_QuotedReferenceSection> {
  final ValueNotifier<bool> _expanded = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _expanded.dispose();
    super.dispose();
  }

  String _summaryLine() {
    final rawSender = widget.reference.originalSender;
    final senderName = rawSender?.displayName?.trim();
    final senderShort = (senderName != null && senderName.isNotEmpty) ? senderName : (rawSender?.emailAddress ?? 'Unknown');
    final sentAt = widget.reference.originalSentAt;
    final attCount = widget.reference.originalAttachments.length;
    final parts = <String>[
      'From: $senderShort',
      if (sentAt != null) DateTimeUtils.formatMessageTimestamp(sentAt),
      if (attCount > 0) '$attCount file${attCount == 1 ? '' : 's'}',
    ];
    return parts.join(' • ');
  }

  Widget _buildOriginalAttachments(BuildContext context) {
    final items = widget.reference.originalAttachments;
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppLayout.spacingSm),
      child: Wrap(
        spacing: AppLayout.spacingXs,
        runSpacing: AppLayout.spacingXs,
        children: [
          for (final item in items)
            InkWell(
              borderRadius: BorderRadius.circular(AppLayout.radiusMd),
              onTap: () => _openComposeAttachmentDetails(context, item),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 230),
                padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingSm, vertical: 6),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppLayout.radiusMd),
                  border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.mimeType.toLowerCase().startsWith('image/') && item.bytes != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Image.memory(item.bytes!, width: 28, height: 28, fit: BoxFit.cover),
                      )
                    else
                      Icon(iconForAttachmentMime(item.mimeType), size: 18, color: colorScheme.primary),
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
                          Text(
                            item.sizeBytes > 0 ? '${item.mimeType} • ${item.readableSize}' : item.mimeType,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(fontSize: 10, color: colorScheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFormattedOriginalBody(BuildContext context) {
    final html = widget.reference.originalHtmlBody?.trim();
    if (html != null && html.isNotEmpty) {
      return HtmlEmailBody(html: html);
    }
    final parsed = EmailBodyFormatter.parse(plainText: widget.reference.originalPlainText);
    final displayText = parsed.mainBody.isNotEmpty ? parsed.mainBody : (widget.reference.originalPlainText?.trim() ?? '');
    if (displayText.isEmpty) {
      return Text(
        'No original message text available.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontStyle: FontStyle.italic),
      );
    }
    return SelectableText(displayText, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.4));
  }

  Widget _buildHeaderMetadataCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final ref = widget.reference;
    final toText = ref.originalTo.map((r) => r.formattedLabel).join(', ');
    final ccText = ref.originalCc.map((r) => r.formattedLabel).join(', ');
    final rows = <(String, String)>[
      if (ref.originalSender != null) ('From', ref.originalSender!.formattedLabel),
      if (toText.isNotEmpty) ('To', toText),
      if (ccText.isNotEmpty) ('Cc', ccText),
      if (ref.originalSentAt != null) ('Date', DateTimeUtils.formatFullDateTime(ref.originalSentAt!)),
      if (ref.originalSubject.trim().isNotEmpty) ('Subject', ref.originalSubject.trim()),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.all(AppLayout.spacingSm),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: BorderRadius.circular(AppLayout.radiusSm),
        border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 58,
                    child: Text(
                      '${row.$1}:',
                      style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Expanded(child: Text(row.$2, style: theme.textTheme.bodySmall)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _openOriginalBottomSheet(BuildContext context) {
    final ref = widget.reference;
    final senderLabel = ref.originalSender?.displayName?.trim().isNotEmpty == true
        ? ref.originalSender!.displayName!.trim()
        : (ref.originalSender?.emailAddress ?? 'Original message');
    final initial = senderLabel.isEmpty ? '?' : senderLabel[0].toUpperCase();

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(AppLayout.spacingMd, 0, AppLayout.spacingMd, AppLayout.spacingMd),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    ref.originalSubject.trim().isNotEmpty ? ref.originalSubject.trim() : 'Original message',
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: AppLayout.spacingSm),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: colorScheme.primaryContainer,
                                foregroundColor: colorScheme.primary,
                                child: Text(initial, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
                              ),
                              const SizedBox(width: AppLayout.spacingSm),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      senderLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                                    ),
                                    if (ref.originalSentAt != null)
                                      Text(
                                        DateTimeUtils.formatMessageTimestamp(ref.originalSentAt!),
                                        style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppLayout.spacingSm),
                          _buildHeaderMetadataCard(sheetContext),
                          const SizedBox(height: AppLayout.spacingMd),
                          _buildFormattedOriginalBody(sheetContext),
                          _buildOriginalAttachments(sheetContext),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isForward = widget.mode == ComposeMode.forward;
    final title = isForward ? 'Forwarded message' : 'Original message';

    if (!widget.included) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingSm, vertical: AppLayout.spacingXs),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          border: Border.all(color: colorScheme.outlineVariant.withValues(alpha: 0.7)),
        ),
        child: Row(
          children: [
            Icon(Icons.format_quote_rounded, size: 18, color: colorScheme.onSurfaceVariant),
            const SizedBox(width: AppLayout.spacingXs),
            Expanded(
              child: Text('$title omitted from reply', style: theme.textTheme.bodySmall?.copyWith(color: colorScheme.onSurfaceVariant)),
            ),
            TextButton(onPressed: widget.onToggleInclude == null ? null : () => widget.onToggleInclude!(true), child: const Text('Include')),
          ],
        ),
      );
    }

    return Container(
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
          Row(
            children: [
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppLayout.radiusSm),
                  onTap: () => _openOriginalBottomSheet(context),
                  child: Row(
                    children: [
                      Icon(isForward ? Icons.forward_to_inbox_outlined : Icons.format_quote_rounded, size: 18, color: colorScheme.primary),
                      const SizedBox(width: AppLayout.spacingXs),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(title, style: theme.textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600)),
                            Text(
                              _summaryLine(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                tooltip: 'View original message',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                padding: const EdgeInsets.all(4),
                icon: const Icon(Icons.open_in_full_rounded, size: 17),
                onPressed: () => _openOriginalBottomSheet(context),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: _expanded,
                builder: (context, expanded, _) => IconButton(
                  tooltip: expanded ? 'Hide quoted text' : 'Show quoted text',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: const EdgeInsets.all(4),
                  icon: Icon(expanded ? Icons.expand_less : Icons.more_horiz, size: 18),
                  onPressed: () => _expanded.value = !expanded,
                ),
              ),
              if (widget.onToggleInclude != null)
                IconButton(
                  tooltip: 'Omit quoted message',
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: const EdgeInsets.all(4),
                  icon: const Icon(Icons.close, size: 17),
                  onPressed: () => widget.onToggleInclude!(false),
                ),
            ],
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _expanded,
            builder: (context, expanded, _) {
              if (!expanded) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: AppLayout.spacingSm),
                child: Container(
                  padding: const EdgeInsets.only(left: AppLayout.spacingSm),
                  decoration: BoxDecoration(
                    border: Border(left: BorderSide(color: colorScheme.outlineVariant, width: 2.5)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildHeaderMetadataCard(context),
                      const SizedBox(height: AppLayout.spacingSm),
                      _buildFormattedOriginalBody(context),
                      _buildOriginalAttachments(context),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

void _openComposeAttachmentDetails(BuildContext context, EmailAttachment attachment, {VoidCallback? onRemove}) {
  final isImage = attachment.mimeType.toLowerCase().startsWith('image/');
  final hasBytes = attachment.bytes != null && attachment.bytes!.isNotEmpty;
  final path = attachment.filePath;
  final hasLocalFile = path != null && path.trim().isNotEmpty && File(path).existsSync();

  if (isImage && (hasBytes || hasLocalFile)) {
    showAttachmentImagePreview(
      context,
      title: attachment.fileName,
      bytes: attachment.bytes,
      filePath: hasLocalFile ? path : null,
      mimeType: attachment.mimeType,
      sizeBytes: attachment.sizeBytes,
      dispositionLabel: 'Attachment',
      copyName: attachment.fileName,
      onRemove: onRemove,
    );
    return;
  }

  showAttachmentDetailsSheet(
    context,
    fileName: attachment.fileName,
    mimeType: attachment.mimeType,
    sizeBytes: attachment.sizeBytes,
    dispositionLabel: 'Attachment',
    filePath: attachment.filePath,
    onRemove: onRemove,
  );
}

class _AttachmentTile extends StatelessWidget {
  const _AttachmentTile({required this.attachment, required this.onRemove});

  final EmailAttachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isImage = attachment.mimeType.toLowerCase().startsWith('image/');
    final hasBytes = attachment.bytes != null && attachment.bytes!.isNotEmpty;
    final path = attachment.filePath;
    final localFile = (path != null && path.trim().isNotEmpty && File(path).existsSync()) ? File(path) : null;

    Widget leading;
    if (isImage && hasBytes) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.memory(attachment.bytes!, width: 36, height: 36, fit: BoxFit.cover),
      );
    } else if (isImage && localFile != null) {
      leading = ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: Image.file(localFile, width: 36, height: 36, fit: BoxFit.cover),
      );
    } else {
      leading = Icon(iconForAttachmentMime(attachment.mimeType), color: colorScheme.primary);
    }

    return InkWell(
      borderRadius: BorderRadius.circular(AppLayout.radiusMd),
      onTap: () => _openComposeAttachmentDetails(context, attachment, onRemove: onRemove),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppLayout.spacingMd, vertical: AppLayout.spacingSm),
        decoration: BoxDecoration(
          color: colorScheme.surface,
          borderRadius: BorderRadius.circular(AppLayout.radiusMd),
          border: Border.all(color: colorScheme.outline),
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppLayout.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(color: colorScheme.onSurface, fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${attachment.mimeType} • ${attachment.readableSize}',
                    style: theme.textTheme.labelSmall?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(onPressed: onRemove, tooltip: 'Remove attachment', icon: const Icon(Icons.close, size: 18)),
          ],
        ),
      ),
    );
  }
}
