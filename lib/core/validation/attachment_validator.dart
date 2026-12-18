import 'dart:io';

import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/features/compose/domain/entities/email_attachment.dart';

/// Validates attachment existence, size limits, and unsafe file extensions.
abstract final class AttachmentValidator {
  static const int defaultMaxTotalBytes = 20 * 1024 * 1024; // 20 MB

  static const Set<String> blockedExtensions = <String>{
    'exe',
    'bat',
    'cmd',
    'com',
    'pif',
    'scr',
    'vbs',
    'vbe',
    'js',
    'jse',
    'msi',
    'sh',
  };

  /// Returns provider-specific maximum message/attachment size limits in bytes.
  ///
  /// Note: Actual SMTP server limits depend on the provider's server policy
  /// and MIME base64 encoding overhead (~33%).
  static int maxTotalBytesForProvider(String providerId) {
    return switch (providerId) {
      'google' => 25 * 1024 * 1024,
      'yahoo' => 25 * 1024 * 1024,
      'microsoft' => 20 * 1024 * 1024,
      'zoho' => 20 * 1024 * 1024,
      _ => defaultMaxTotalBytes,
    };
  }

  /// Validates a single attachment file before adding or sending.
  static void validateAttachment(
    EmailAttachment attachment, {
    bool checkFileExists = true,
  }) {
    final ext = _extensionOf(attachment.fileName);
    if (blockedExtensions.contains(ext)) {
      throw ValidationFailure(
        message: 'File type ".$ext" is blocked for security reasons.',
      );
    }

    if (attachment.sizeBytes < 0) {
      throw ValidationFailure(
        message: 'Invalid file size for "${attachment.fileName}".',
      );
    }

    if (checkFileExists) {
      final hasInMemoryBytes =
          attachment.bytes != null && attachment.bytes!.isNotEmpty;
      final path = attachment.filePath;
      if (!hasInMemoryBytes &&
          (path == null || path.trim().isEmpty || !File(path).existsSync())) {
        throw ValidationFailure(
          message:
              'Attachment "${attachment.fileName}" is missing or inaccessible.',
        );
      }
    }
  }

  /// Validates total attachment size against [maxTotalBytes].
  static void validateTotalSize(
    List<EmailAttachment> attachments, {
    int maxTotalBytes = defaultMaxTotalBytes,
  }) {
    var total = 0;
    for (final a in attachments) {
      total += a.sizeBytes;
    }
    if (total > maxTotalBytes) {
      final limitMb = (maxTotalBytes / (1024 * 1024)).toStringAsFixed(0);
      throw ValidationFailure(
        message: 'Total attachments exceed the $limitMb MB provider limit.',
      );
    }
  }

  static String inferMimeType(String fileName) {
    final ext = _extensionOf(fileName);
    return switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'jpg' || 'jpeg' => 'image/jpeg',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      'txt' => 'text/plain',
      'csv' => 'text/csv',
      'html' || 'htm' => 'text/html',
      'json' => 'application/json',
      'zip' => 'application/zip',
      'doc' => 'application/msword',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      _ => 'application/octet-stream',
    };
  }

  static String _extensionOf(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == fileName.length - 1) {
      return '';
    }
    return fileName.substring(dotIndex + 1).toLowerCase();
  }
}
