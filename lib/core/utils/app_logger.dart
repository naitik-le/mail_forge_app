import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

/// Safe debug-only logger for MailForge diagnostics powered by `package:logger`.
///
/// Automatically redacts common secret patterns (passwords, tokens, auth headers)
/// and suppresses all output in release builds.
abstract final class AppLogger {
  static final Logger _logger = Logger(
    filter: DevelopmentFilter(),
    printer: PrettyPrinter(
      methodCount: 0,
      errorMethodCount: 6,
      lineLength: 100,
      colors: true,
      printEmojis: true,
      dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart,
    ),
  );

  static final RegExp _bearerPattern = RegExp(r'\b(Bearer|Basic)\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);

  static final RegExp _secretKeyValuePattern = RegExp(
    r'\b(password|passwd|pwd|access_?token|refresh_?token|id_?token|auth_?token|token|secret|client_?secret|api_?key)\b\s*([:=])\s*([^\s,;]+)',
    caseSensitive: false,
  );

  /// Redacts sensitive credential values from [input] before logging.
  static String sanitize(String input) {
    if (input.isEmpty) return input;
    return input
        .replaceAllMapped(_bearerPattern, (m) => '${m[1]} [REDACTED]')
        .replaceAllMapped(_secretKeyValuePattern, (m) => '${m[1]}${m[2]}[REDACTED]');
  }

  static void debug(String tag, String message) {
    if (!kDebugMode) return;
    _logger.d(_format(tag, message));
  }

  static void info(String tag, String message) {
    if (!kDebugMode) return;
    _logger.i(_format(tag, message));
  }

  static void warning(String tag, String message) {
    if (!kDebugMode) return;
    _logger.w(_format(tag, message));
  }

  static void error(String tag, String message, [Object? error, StackTrace? stackTrace]) {
    if (!kDebugMode) return;
    final sanitizedError = error != null ? sanitize(error.toString()) : null;
    _logger.e(_format(tag, message), error: sanitizedError, stackTrace: stackTrace);
  }

  static String _format(String tag, String message) {
    return '[$tag] ${sanitize(message)}';
  }
}
