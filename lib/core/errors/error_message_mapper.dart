import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:mail_forge/core/errors/email_failure.dart';

/// Maps internal exceptions and failures to clean, user-friendly messages
/// without exposing raw technical details, plugin channels, or credentials.
abstract final class ErrorMessageMapper {
  static String toUserMessage(
    Object error, {
    String fallback = 'Something went wrong. Please try again.',
  }) {
    if (error is EmailFailure) {
      return error.message;
    }
    if (error is MissingPluginException) {
      return 'Local storage is not ready yet. Please restart the app and try again.';
    }
    if (error is TimeoutException) {
      return 'The connection timed out. Please check your internet connection and try again.';
    }
    if (error is SocketException) {
      return 'Network unavailable. Please check your internet connection and try again.';
    }
    if (error is FormatException) {
      return 'Received unexpected data. Please try again.';
    }
    return fallback;
  }
}
