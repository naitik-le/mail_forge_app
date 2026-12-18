import 'package:flutter/material.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';

/// Touch-friendly recipient chip input supporting Enter, comma, and Done actions.
class RecipientChipField extends StatelessWidget {
  const RecipientChipField({
    super.key,
    required this.label,
    required this.recipients,
    required this.controller,
    required this.onAddRecipient,
    required this.onRemoveRecipient,
    this.trailing,
  });

  final String label;
  final List<EmailRecipient> recipients;
  final TextEditingController controller;
  final bool Function(String rawInput) onAddRecipient;
  final ValueChanged<EmailRecipient> onRemoveRecipient;
  final Widget? trailing;

  void _commitCurrentInput() {
    final text = controller.text.trim();
    if (text.isEmpty) return;
    final added = onAddRecipient(text);
    if (added) {
      controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            ?trailing,
          ],
        ),
        const SizedBox(height: AppLayout.spacingXs),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppLayout.spacingSm,
            vertical: AppLayout.spacingXs,
          ),
          decoration: BoxDecoration(
            color: colorScheme.surface,
            borderRadius: BorderRadius.circular(AppLayout.radiusMd),
            border: Border.all(color: colorScheme.outline),
          ),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final recipient in recipients)
                InputChip(
                  label: Text(
                    recipient.displayName?.isNotEmpty == true
                        ? recipient.displayName!
                        : recipient.emailAddress,
                  ),
                  tooltip: recipient.emailAddress,
                  onDeleted: () => onRemoveRecipient(recipient),
                  visualDensity: VisualDensity.compact,
                ),
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 160, maxWidth: 320),
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'Add email (Enter or comma)',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    isDense: true,
                    filled: false,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 8,
                    ),
                  ),
                  onChanged: (value) {
                    if (value.endsWith(',') || value.endsWith(';')) {
                      final candidate = value
                          .substring(0, value.length - 1)
                          .trim();
                      if (candidate.isNotEmpty && onAddRecipient(candidate)) {
                        controller.clear();
                      }
                    }
                  },
                  onSubmitted: (_) => _commitCurrentInput(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
