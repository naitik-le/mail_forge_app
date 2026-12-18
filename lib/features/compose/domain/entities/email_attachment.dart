import 'package:flutter/foundation.dart';

const Object _attachmentUnset = Object();

/// Immutable attachment metadata model for compose drafts and outgoing mail.
///
/// Stores file path and metadata rather than loading large binaries into
/// memory or persisting file bytes into SQLite.
@immutable
class EmailAttachment {
  const EmailAttachment({required this.id, required this.fileName, required this.mimeType, required this.sizeBytes, this.filePath, this.bytes});

  final String id;
  final String fileName;
  final String mimeType;
  final int sizeBytes;
  final String? filePath;

  /// Optional in-memory bytes for forwarded cached attachments without a local path.
  final Uint8List? bytes;

  String get readableSize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    final kb = sizeBytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(1)} MB';
  }

  EmailAttachment copyWith({
    String? id,
    String? fileName,
    String? mimeType,
    int? sizeBytes,
    Object? filePath = _attachmentUnset,
    Object? bytes = _attachmentUnset,
  }) {
    return EmailAttachment(
      id: id ?? this.id,
      fileName: fileName ?? this.fileName,
      mimeType: mimeType ?? this.mimeType,
      sizeBytes: sizeBytes ?? this.sizeBytes,
      filePath: identical(filePath, _attachmentUnset) ? this.filePath : filePath as String?,
      bytes: identical(bytes, _attachmentUnset) ? this.bytes : bytes as Uint8List?,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'fileName': fileName,
    'mimeType': mimeType,
    'sizeBytes': sizeBytes,
    if (filePath != null) 'filePath': filePath,
  };

  factory EmailAttachment.fromJson(Map<String, dynamic> json) {
    return EmailAttachment(
      id: json['id'] as String,
      fileName: json['fileName'] as String,
      mimeType: json['mimeType'] as String,
      sizeBytes: json['sizeBytes'] as int,
      filePath: json['filePath'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailAttachment &&
        other.id == id &&
        other.fileName == fileName &&
        other.mimeType == mimeType &&
        other.sizeBytes == sizeBytes &&
        other.filePath == filePath;
  }

  @override
  int get hashCode => Object.hash(id, fileName, mimeType, sizeBytes, filePath);
}
