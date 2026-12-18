/// Application-wide constants for MailForge.
abstract final class AppConstants {
  static const String appName = 'Mail Forge';
  static const String defaultInboxFolder = 'INBOX';

  // Network & protocol timeouts
  static const Duration networkProbeTimeout = Duration(seconds: 5);
  static const Duration connectionTimeout = Duration(seconds: 20);
  static const Duration requestTimeout = Duration(seconds: 30);

  // Sync & pagination defaults
  static const int defaultMessageFetchLimit = 50;
  static const int maxAttachmentSizeBytes = 25 * 1024 * 1024; // 25 MB

  // Common user-facing fallback messages
  static const String genericErrorMessage =
      'Something went wrong. Please try again.';
  static const String noInternetMessage =
      'No internet connection. Please check your network and try again.';
}
