import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Per-account background sync and notification preferences.
@immutable
class AccountSyncSettings {
  const AccountSyncSettings({
    required this.accountId,
    this.syncIntervalMinutes = 15,
    this.enableImapIdle = true,
    this.enableNotifications = true,
    this.showNotificationPreview = true,
    this.syncedMailboxPaths = const <String>['INBOX'],
  });

  final String accountId;
  final int syncIntervalMinutes;
  final bool enableImapIdle;
  final bool enableNotifications;
  final bool showNotificationPreview;
  final List<String> syncedMailboxPaths;

  AccountSyncSettings copyWith({
    int? syncIntervalMinutes,
    bool? enableImapIdle,
    bool? enableNotifications,
    bool? showNotificationPreview,
    List<String>? syncedMailboxPaths,
  }) {
    return AccountSyncSettings(
      accountId: accountId,
      syncIntervalMinutes: syncIntervalMinutes ?? this.syncIntervalMinutes,
      enableImapIdle: enableImapIdle ?? this.enableImapIdle,
      enableNotifications: enableNotifications ?? this.enableNotifications,
      showNotificationPreview:
          showNotificationPreview ?? this.showNotificationPreview,
      syncedMailboxPaths: syncedMailboxPaths ?? this.syncedMailboxPaths,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'accountId': accountId,
    'syncIntervalMinutes': syncIntervalMinutes,
    'enableImapIdle': enableImapIdle,
    'enableNotifications': enableNotifications,
    'showNotificationPreview': showNotificationPreview,
    'syncedMailboxPaths': syncedMailboxPaths,
  };

  String toJsonString() => jsonEncode(toJson());

  factory AccountSyncSettings.fromJson(Map<String, Object?> json) {
    final rawFolders = json['syncedMailboxPaths'];
    final folders = rawFolders is List
        ? rawFolders.whereType<String>().toList(growable: false)
        : const <String>['INBOX'];
    return AccountSyncSettings(
      accountId: json['accountId'] as String? ?? '',
      syncIntervalMinutes: json['syncIntervalMinutes'] as int? ?? 15,
      enableImapIdle: json['enableImapIdle'] as bool? ?? true,
      enableNotifications: json['enableNotifications'] as bool? ?? true,
      showNotificationPreview: json['showNotificationPreview'] as bool? ?? true,
      syncedMailboxPaths: folders.isEmpty ? const <String>['INBOX'] : folders,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AccountSyncSettings &&
        other.accountId == accountId &&
        other.syncIntervalMinutes == syncIntervalMinutes &&
        other.enableImapIdle == enableImapIdle &&
        other.enableNotifications == enableNotifications &&
        other.showNotificationPreview == showNotificationPreview &&
        listEquals(other.syncedMailboxPaths, syncedMailboxPaths);
  }

  @override
  int get hashCode => Object.hash(
    accountId,
    syncIntervalMinutes,
    enableImapIdle,
    enableNotifications,
    showNotificationPreview,
    Object.hashAll(syncedMailboxPaths),
  );
}
