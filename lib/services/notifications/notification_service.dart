import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'package:mail_forge/core/utils/app_logger.dart';
import 'package:mail_forge/features/accounts/domain/entities/email_account.dart';
import 'package:mail_forge/features/inbox/domain/entities/cached_email_message.dart';
import 'package:mail_forge/features/sync/domain/entities/account_sync_settings.dart';
import 'package:mail_forge/features/sync/domain/entities/sync_conflict_record.dart';

/// Contract for local incoming-email notifications with deduplication and tap routing.
abstract interface class NotificationService {
  Future<void> initialize();

  Future<bool> requestPermission();

  Future<bool> isPermissionGranted();

  Stream<EmailNotificationPayload> get onNotificationTapped;

  Future<void> notifyNewMessages({
    required EmailAccount account,
    required AccountSyncSettings settings,
    required List<CachedEmailMessage> newMessages,
  });

  void clearDeduplicationForAccount(String accountId);

  Future<void> dispose();
}

/// Production [NotificationService] backed by `flutter_local_notifications`.
class LocalNotificationService implements NotificationService {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin}) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String _channelId = 'mailforge_incoming_mail';
  static const String _channelName = 'Incoming Emails';
  static const String _channelDescription = 'Notifications for newly synchronized emails';

  final FlutterLocalNotificationsPlugin _plugin;
  final StreamController<EmailNotificationPayload> _tapController = StreamController<EmailNotificationPayload>.broadcast();
  final Set<String> _notifiedKeys = <String>{};
  bool _initialized = false;

  @override
  Stream<EmailNotificationPayload> get onNotificationTapped => _tapController.stream;

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinInit = DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false);
    const settings = InitializationSettings(android: androidInit, iOS: darwinInit, macOS: darwinInit);

    await _plugin.initialize(settings: settings, onDidReceiveNotificationResponse: _handleResponse);

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      const AndroidNotificationChannel(_channelId, _channelName, description: _channelDescription, importance: Importance.defaultImportance),
    );

    _initialized = true;
  }

  void _handleResponse(NotificationResponse response) {
    final raw = response.payload;
    if (raw == null || raw.isEmpty) return;
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, Object?>) return;
      final payload = EmailNotificationPayload(
        accountId: map['accountId'] as String? ?? '',
        mailboxPath: map['mailboxPath'] as String? ?? 'INBOX',
        messageKey: map['messageKey'] as String? ?? '',
        senderName: map['senderName'] as String? ?? '',
        subject: map['subject'] as String? ?? '',
        preview: map['preview'] as String? ?? '',
        receivedAt: DateTime.fromMillisecondsSinceEpoch(map['receivedAtMs'] as int? ?? 0, isUtc: true),
      );
      if (!_tapController.isClosed) {
        _tapController.add(payload);
      }
    } catch (e) {
      AppLogger.warning('NOTIFY', 'Failed to parse notification payload: $e');
    }
  }

  @override
  Future<bool> requestPermission() async {
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await androidPlugin?.requestNotificationsPermission() ?? true;
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final iosPlugin = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      return await iosPlugin?.requestPermissions(alert: true, badge: true, sound: true) ?? false;
    }
    return true;
  }

  @override
  Future<bool> isPermissionGranted() async {
    await initialize();
    if (defaultTargetPlatform == TargetPlatform.android) {
      final androidPlugin = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      return await androidPlugin?.areNotificationsEnabled() ?? true;
    }
    return true;
  }

  @override
  Future<void> notifyNewMessages({
    required EmailAccount account,
    required AccountSyncSettings settings,
    required List<CachedEmailMessage> newMessages,
  }) async {
    if (!settings.enableNotifications || newMessages.isEmpty) return;
    await initialize();
    if (!await isPermissionGranted()) return;

    for (final msg in newMessages) {
      if (msg.accountId != account.id || msg.isRead) continue;
      final dedupKey = msg.globalUniqueKey;
      if (!_notifiedKeys.add(dedupKey)) continue;

      final body = settings.showNotificationPreview && msg.preview.isNotEmpty ? '${msg.subject} — ${msg.preview}' : msg.subject;

      final senderDisplay = msg.displaySender;
      final payloadJson = jsonEncode(<String, Object?>{
        'accountId': msg.accountId,
        'mailboxPath': msg.mailboxPath,
        'messageKey': msg.messageKey,
        'senderName': senderDisplay,
        'subject': msg.subject,
        'preview': settings.showNotificationPreview ? msg.preview : '',
        'receivedAtMs': (msg.receivedAt ?? DateTime.now().toUtc()).toUtc().millisecondsSinceEpoch,
      });

      await _plugin.show(
        id: dedupKey.hashCode & 0x7fffffff,
        title: senderDisplay.isNotEmpty ? senderDisplay : account.emailAddress,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            _channelName,
            channelDescription: _channelDescription,
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
            groupKey: 'mailforge_${account.id}',
          ),
          iOS: DarwinNotificationDetails(threadIdentifier: 'mailforge_${account.id}'),
        ),
        payload: payloadJson,
      );
    }
  }

  @override
  void clearDeduplicationForAccount(String accountId) {
    _notifiedKeys.removeWhere((k) => k.startsWith('$accountId::'));
  }

  @override
  Future<void> dispose() async {
    await _tapController.close();
  }
}

/// In-memory [NotificationService] for unit and widget tests.
class InMemoryNotificationService implements NotificationService {
  InMemoryNotificationService({this.permissionGranted = true});

  bool permissionGranted;
  final List<EmailNotificationPayload> shownNotifications = <EmailNotificationPayload>[];
  final Set<String> _notifiedKeys = <String>{};
  final StreamController<EmailNotificationPayload> _tapController = StreamController<EmailNotificationPayload>.broadcast();

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<bool> isPermissionGranted() async => permissionGranted;

  @override
  Stream<EmailNotificationPayload> get onNotificationTapped => _tapController.stream;

  void simulateTap(EmailNotificationPayload payload) {
    if (!_tapController.isClosed) {
      _tapController.add(payload);
    }
  }

  @override
  Future<void> notifyNewMessages({
    required EmailAccount account,
    required AccountSyncSettings settings,
    required List<CachedEmailMessage> newMessages,
  }) async {
    if (!settings.enableNotifications || !permissionGranted) return;

    for (final msg in newMessages) {
      if (msg.accountId != account.id || msg.isRead) continue;
      if (!_notifiedKeys.add(msg.globalUniqueKey)) continue;

      shownNotifications.add(
        EmailNotificationPayload(
          accountId: msg.accountId,
          mailboxPath: msg.mailboxPath,
          messageKey: msg.messageKey,
          senderName: msg.displaySender,
          subject: msg.subject,
          preview: settings.showNotificationPreview ? msg.preview : '',
          receivedAt: msg.receivedAt ?? DateTime.now().toUtc(),
        ),
      );
    }
  }

  @override
  void clearDeduplicationForAccount(String accountId) {
    _notifiedKeys.removeWhere((k) => k.startsWith('$accountId::'));
  }

  @override
  Future<void> dispose() async {
    await _tapController.close();
  }
}
