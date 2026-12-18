import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';

/// Global online/offline state watched by [MailForgeApp] to display or hide
/// the No Network overlay automatically.
final networkStatusProvider = NotifierProvider<NetworkStatusNotifier, bool>(
  NetworkStatusNotifier.new,
);

/// Tracks real-time internet reachability via [NetworkChecker] without
/// crashing in headless widget-test environments lacking platform channels.
class NetworkStatusNotifier extends Notifier<bool> {
  static const Duration _connectivityDebounce = Duration(milliseconds: 600);

  StreamSubscription<List<ConnectivityResult>>? _transportSub;
  StreamSubscription<bool>? _reachabilitySub;
  Timer? _debounceTimer;
  Timer? _offlinePollTimer;
  AppLifecycleListener? _lifecycleListener;

  @override
  bool build() {
    final checker = ref.watch(networkCheckerProvider);

    _transportSub?.cancel();
    try {
      _transportSub = checker.onTransportChanged.listen(
        (results) => _handleTransportChange(checker, results),
        onError: (_) {},
      );
    } on MissingPluginException {
      // Headless widget tests without connectivity_plus platform channels.
    } catch (_) {}

    _reachabilitySub?.cancel();
    _reachabilitySub = checker.onReachabilityChanged.listen(
      _updateStatus,
      onError: (_) {},
    );

    _lifecycleListener?.dispose();
    _lifecycleListener = AppLifecycleListener(
      onResume: () => recheck(),
    );

    ref.onDispose(() {
      _transportSub?.cancel();
      _transportSub = null;
      _reachabilitySub?.cancel();
      _reachabilitySub = null;
      _debounceTimer?.cancel();
      _debounceTimer = null;
      _offlinePollTimer?.cancel();
      _offlinePollTimer = null;
      _lifecycleListener?.dispose();
      _lifecycleListener = null;
    });

    Future.microtask(recheck);
    return true;
  }

  void _handleTransportChange(
    NetworkChecker checker,
    List<ConnectivityResult> results,
  ) {
    _debounceTimer?.cancel();
    checker.invalidateCache();

    final hasTransport = results.any((r) => r != ConnectivityResult.none);
    if (!hasTransport) {
      _updateStatus(false);
      return;
    }

    // Debounce rapid interface handoffs (e.g. Wi-Fi <-> cellular) before probing.
    _debounceTimer = Timer(_connectivityDebounce, () {
      recheck();
    });
  }

  void _updateStatus(bool online) {
    if (!ref.mounted) return;
    state = online;
    if (online) {
      _offlinePollTimer?.cancel();
      _offlinePollTimer = null;
    } else {
      _offlinePollTimer ??= Timer.periodic(
        const Duration(seconds: 4),
        (_) => recheck(),
      );
    }
  }

  /// Re-evaluates actual internet reachability and updates state.
  Future<bool> recheck() async {
    if (!ref.mounted) return false;
    final checker = ref.read(networkCheckerProvider);
    try {
      final online = await checker.hasNetworkConnection(forceRefresh: true);
      if (!ref.mounted) return online;
      _updateStatus(online);
      return online;
    } on MissingPluginException {
      return ref.mounted ? state : true;
    } catch (_) {
      return ref.mounted ? state : true;
    }
  }
}
