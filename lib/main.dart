import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/app/app.dart';
import 'package:mail_forge/core/utils/app_logger.dart';

/// Entry point for the MailForge application.
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
    AppLogger.error(
      'FLUTTER',
      details.exceptionAsString(),
      details.exception,
      details.stack,
    );
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    AppLogger.error('PLATFORM', 'Uncaught platform error', error, stack);
    return true;
  };

  runApp(const ProviderScope(child: MailForgeApp()));
}
