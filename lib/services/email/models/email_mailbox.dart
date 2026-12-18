import 'package:flutter/foundation.dart';

/// Semantic role of a mailbox/folder reported by the mail server.
enum MailboxRole { inbox, sent, drafts, archive, trash, junk, allMail, other }

/// Provider-independent representation of a mail folder/mailbox.
@immutable
class EmailMailbox {
  const EmailMailbox({
    required this.name,
    required this.encodedPath,
    this.role = MailboxRole.other,
    this.unreadCount = 0,
    this.totalCount = 0,
    this.flags = const <String>[],
    this.pathSeparator = '/',
    this.hasChildren = false,
    this.isSelectable = true,
    this.uidValidity,
  });

  final String name;
  final String encodedPath;
  final MailboxRole role;
  final int unreadCount;
  final int totalCount;
  final List<String> flags;
  final String pathSeparator;
  final bool hasChildren;
  final bool isSelectable;
  final int? uidValidity;

  /// Nesting depth derived from [encodedPath] and [pathSeparator].
  int get depth {
    if (pathSeparator.isEmpty || !encodedPath.contains(pathSeparator)) {
      return 0;
    }
    final segments = encodedPath.split(pathSeparator).where((s) => s.isNotEmpty).length;
    return segments > 1 ? segments - 1 : 0;
  }

  /// Parent mailbox path when nested, or `null` for top-level folders.
  String? get parentPath {
    if (pathSeparator.isEmpty || !encodedPath.contains(pathSeparator)) {
      return null;
    }
    final idx = encodedPath.lastIndexOf(pathSeparator);
    if (idx <= 0) return null;
    return encodedPath.substring(0, idx);
  }

  EmailMailbox copyWith({
    String? name,
    String? encodedPath,
    MailboxRole? role,
    int? unreadCount,
    int? totalCount,
    List<String>? flags,
    String? pathSeparator,
    bool? hasChildren,
    bool? isSelectable,
    int? uidValidity,
    bool clearUidValidity = false,
  }) {
    return EmailMailbox(
      name: name ?? this.name,
      encodedPath: encodedPath ?? this.encodedPath,
      role: role ?? this.role,
      unreadCount: unreadCount ?? this.unreadCount,
      totalCount: totalCount ?? this.totalCount,
      flags: flags ?? this.flags,
      pathSeparator: pathSeparator ?? this.pathSeparator,
      hasChildren: hasChildren ?? this.hasChildren,
      isSelectable: isSelectable ?? this.isSelectable,
      uidValidity: clearUidValidity ? null : (uidValidity ?? this.uidValidity),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is EmailMailbox &&
        other.name == name &&
        other.encodedPath == encodedPath &&
        other.role == role &&
        other.unreadCount == unreadCount &&
        other.totalCount == totalCount &&
        listEquals(other.flags, flags) &&
        other.pathSeparator == pathSeparator &&
        other.hasChildren == hasChildren &&
        other.isSelectable == isSelectable &&
        other.uidValidity == uidValidity;
  }

  @override
  int get hashCode =>
      Object.hash(name, encodedPath, role, unreadCount, totalCount, Object.hashAll(flags), pathSeparator, hasChildren, isSelectable, uidValidity);
}
