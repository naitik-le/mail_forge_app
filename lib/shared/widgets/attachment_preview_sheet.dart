import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:mail_forge/core/constants/app_layout.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';

/// Formats a byte count into a human-readable string (e.g. `2.0 KB`).
String formatAttachmentSize(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Returns a standard Material icon matching [mimeType].
IconData iconForAttachmentMime(String mimeType) {
  final mime = mimeType.toLowerCase();
  if (mime.startsWith('image/')) return Icons.image_outlined;
  if (mime == 'application/pdf') return Icons.picture_as_pdf_outlined;
  if (mime.startsWith('text/')) return Icons.description_outlined;
  return Icons.attach_file_rounded;
}

/// Opens a zoomable image preview dialog with attachment details and actions.
void showAttachmentImagePreview(
  BuildContext context, {
  required String title,
  Uint8List? bytes,
  String? filePath,
  String? imageUrl,
  String? mimeType,
  int? sizeBytes,
  String? dispositionLabel,
  String? copyName,
  VoidCallback? onRemove,
}) {
  final sizeText = formatAttachmentSize(sizeBytes);
  final detailParts = <String>[
    if (mimeType != null && mimeType.trim().isNotEmpty) mimeType.trim(),
    if (sizeText.isNotEmpty) sizeText,
    if (dispositionLabel != null && dispositionLabel.trim().isNotEmpty)
      dispositionLabel.trim(),
  ];

  File? localFile;
  if (filePath != null && filePath.trim().isNotEmpty) {
    final candidate = File(filePath);
    if (candidate.existsSync()) localFile = candidate;
  }

  Widget imageContent;
  if (bytes != null) {
    imageContent = InteractiveViewer(
      child: Image.memory(bytes, fit: BoxFit.contain),
    );
  } else if (localFile != null) {
    imageContent = InteractiveViewer(
      child: Image.file(localFile, fit: BoxFit.contain),
    );
  } else if (imageUrl != null && imageUrl.isNotEmpty) {
    imageContent = InteractiveViewer(
      child: Image.network(
        imageUrl,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) => const Padding(
          padding: EdgeInsets.all(AppLayout.spacingLg),
          child: Center(child: Icon(Icons.broken_image_outlined, size: 40)),
        ),
      ),
    );
  } else {
    showAttachmentDetailsSheet(
      context,
      fileName: copyName ?? title,
      mimeType: mimeType ?? 'image/*',
      sizeBytes: sizeBytes,
      dispositionLabel: dispositionLabel ?? 'Attachment',
      onRemove: onRemove,
    );
    return;
  }

  final fileNameToCopy = copyName ?? title;

  showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final colorScheme = theme.colorScheme;
      return Dialog(
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppLayout.spacingMd,
                AppLayout.spacingSm,
                AppLayout.spacingXs,
                AppLayout.spacingSm,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (detailParts.isNotEmpty)
                          Text(
                            detailParts.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 360),
              child: imageContent,
            ),
            if (copyName != null || onRemove != null)
              Padding(
                padding: const EdgeInsets.all(AppLayout.spacingSm),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: fileNameToCopy),
                          );
                          Navigator.of(dialogContext).pop();
                          AppSnackBar.showSuccess(
                            context,
                            message: 'Filename copied to clipboard.',
                          );
                        },
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Copy Filename'),
                      ),
                    ),
                    if (onRemove != null) ...[
                      const SizedBox(width: AppLayout.spacingSm),
                      IconButton.outlined(
                        tooltip: 'Remove attachment',
                        onPressed: () {
                          Navigator.of(dialogContext).pop();
                          onRemove();
                        },
                        icon: Icon(
                          Icons.delete_outline,
                          color: colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Opens a bottom sheet showing attachment metadata and filename actions.
void showAttachmentDetailsSheet(
  BuildContext context, {
  required String fileName,
  required String mimeType,
  int? sizeBytes,
  String dispositionLabel = 'Attachment',
  String? filePath,
  VoidCallback? onRemove,
}) {
  final sizeText = formatAttachmentSize(sizeBytes);
  final detailParts = <String>[
    mimeType,
    if (sizeText.isNotEmpty) sizeText,
    dispositionLabel,
  ];
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      final colorScheme = theme.colorScheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppLayout.spacingMd,
            0,
            AppLayout.spacingMd,
            AppLayout.spacingMd,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    iconForAttachmentMime(mimeType),
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: AppLayout.spacingSm),
                  Expanded(
                    child: Text(
                      fileName,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppLayout.spacingXs),
              Text(
                detailParts.join(' • '),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (filePath != null && filePath.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  filePath,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: AppLayout.spacingMd),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: fileName));
                        Navigator.of(sheetContext).pop();
                        AppSnackBar.showSuccess(
                          context,
                          message: 'Filename copied to clipboard.',
                        );
                      },
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy Filename'),
                    ),
                  ),
                  if (onRemove != null) ...[
                    const SizedBox(width: AppLayout.spacingSm),
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        onRemove();
                      },
                      icon: Icon(
                        Icons.delete_outline,
                        color: colorScheme.error,
                      ),
                      label: Text(
                        'Remove',
                        style: TextStyle(color: colorScheme.error),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
