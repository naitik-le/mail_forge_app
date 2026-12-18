import 'package:flutter/material.dart';

import 'package:mail_forge/services/email/models/email_mailbox.dart';

/// Single source of truth for [MailboxRole] metadata: display label,
/// sort priority, provider-specific fallback folder names, and icon.
///
/// To add a new mailbox role/tag in the future, add it to [MailboxRole] and
/// register one [MailboxRoleConfig] entry in [_registry].
@immutable
class MailboxRoleConfig {
  const MailboxRoleConfig({
    required this.role,
    required this.label,
    required this.sortOrder,
    required this.icon,
    this.fallbackNames = const <String>[],
  });

  final MailboxRole role;
  final String label;
  final int sortOrder;
  final IconData icon;
  final List<String> fallbackNames;

  static const Map<MailboxRole, MailboxRoleConfig> _registry = <MailboxRole, MailboxRoleConfig>{
    MailboxRole.inbox: MailboxRoleConfig(
      role: MailboxRole.inbox,
      label: 'Inbox',
      sortOrder: 0,
      icon: Icons.mail_outlined,
      fallbackNames: <String>['inbox'],
    ),
    MailboxRole.sent: MailboxRoleConfig(
      role: MailboxRole.sent,
      label: 'Sent',
      sortOrder: 1,
      icon: Icons.send_outlined,
      fallbackNames: <String>['sent', 'sent items', 'sent mail', '[gmail]/sent mail'],
    ),
    MailboxRole.drafts: MailboxRoleConfig(
      role: MailboxRole.drafts,
      label: 'Drafts',
      sortOrder: 2,
      icon: Icons.insert_drive_file_outlined,
      fallbackNames: <String>['drafts', 'draft', '[gmail]/drafts'],
    ),
    MailboxRole.archive: MailboxRoleConfig(
      role: MailboxRole.archive,
      label: 'Archive',
      sortOrder: 3,
      icon: Icons.archive_outlined,
      fallbackNames: <String>['archive', 'archives', 'all mail', '[gmail]/all mail'],
    ),
    MailboxRole.junk: MailboxRoleConfig(
      role: MailboxRole.junk,
      label: 'Spam/Junk',
      sortOrder: 4,
      icon: Icons.report_gmailerrorred_outlined,
      fallbackNames: <String>['junk', 'spam', 'junk e-mail', 'junk email', '[gmail]/spam'],
    ),
    MailboxRole.trash: MailboxRoleConfig(
      role: MailboxRole.trash,
      label: 'Trash',
      sortOrder: 5,
      icon: Icons.delete_outline,
      fallbackNames: <String>['trash', 'deleted', 'deleted items', 'bin', '[gmail]/trash'],
    ),
    MailboxRole.allMail: MailboxRoleConfig(
      role: MailboxRole.allMail,
      label: 'All Mail',
      sortOrder: 6,
      icon: Icons.all_inbox_outlined,
      fallbackNames: <String>['all mail', '[gmail]/all mail'],
    ),
    MailboxRole.other: MailboxRoleConfig(role: MailboxRole.other, label: 'Folder', sortOrder: 7, icon: Icons.folder_outlined),
  };

  static MailboxRoleConfig of(MailboxRole role) {
    return _registry[role] ?? _registry[MailboxRole.other]!;
  }

  /// Infers a [MailboxRole] from a mailbox name or encoded path when server
  /// attributes are unavailable.
  static MailboxRole inferFromPath(String path) {
    final lower = path.toLowerCase();
    for (final entry in _registry.values) {
      if (entry.role == MailboxRole.other) continue;
      for (final candidate in entry.fallbackNames) {
        if (lower == candidate || lower.endsWith('/$candidate')) {
          return entry.role;
        }
      }
    }
    if (lower.contains('trash') || lower.contains('deleted')) {
      return MailboxRole.trash;
    }
    if (lower.contains('junk') || lower.contains('spam')) {
      return MailboxRole.junk;
    }
    if (lower.contains('archive')) return MailboxRole.archive;
    if (lower.contains('sent')) return MailboxRole.sent;
    if (lower.contains('draft')) return MailboxRole.drafts;
    return MailboxRole.other;
  }
}
