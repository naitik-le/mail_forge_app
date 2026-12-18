import 'dart:async';

import 'package:flutter/foundation.dart';

/// Delays invoking an action until [delay] has elapsed since the last call.
///
/// Useful for search inputs, draft auto-save, and validation triggers.
class Debouncer {
  Debouncer({this.delay = const Duration(milliseconds: 350)});

  final Duration delay;
  Timer? _timer;

  bool get isActive => _timer?.isActive ?? false;

  /// Schedules [action] to run after [delay], cancelling any pending call.
  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  /// Cancels any pending scheduled action.
  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  /// Releases timer resources. Call from `State.dispose` or provider `onDispose`.
  void dispose() {
    cancel();
  }
}
