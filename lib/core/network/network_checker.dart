import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';

import 'package:mail_forge/core/errors/email_failure.dart';

typedef ConnectivityCheckFn = Future<List<ConnectivityResult>> Function();
typedef HostLookupFn = Future<List<InternetAddress>> Function(String host);
typedef ConnectivityStreamFn = Stream<List<ConnectivityResult>> Function();

/// Global network connectivity checker backed by `connectivity_plus` and
/// a `google.com` DNS lookup to verify actual internet access before
/// initiating IMAP, SMTP, or discovery calls.
class NetworkChecker {
  NetworkChecker({
    Connectivity? connectivity,
    ConnectivityCheckFn? checkConnectivityFn,
    ConnectivityStreamFn? connectivityStreamFn,
    HostLookupFn? lookupFn,
    this.probeHost = 'google.com',
    this.timeout = const Duration(seconds: 5),
    this.cacheDuration = const Duration(seconds: 5),
  }) : _checkConnectivityFn =
           checkConnectivityFn ??
           (connectivity ?? Connectivity()).checkConnectivity,
       _connectivityStreamFn =
           connectivityStreamFn ??
           (() => (connectivity ?? Connectivity()).onConnectivityChanged),
       _lookupFn = lookupFn ?? InternetAddress.lookup;

  final ConnectivityCheckFn _checkConnectivityFn;
  final ConnectivityStreamFn _connectivityStreamFn;
  final HostLookupFn _lookupFn;
  final String probeHost;
  final Duration timeout;
  final Duration cacheDuration;
  final StreamController<bool> _reachabilityController =
      StreamController<bool>.broadcast();
  bool? _lastKnownReachability;
  DateTime? _lastProbeTime;

  /// Raw transport change stream from `connectivity_plus`.
  Stream<List<ConnectivityResult>> get onTransportChanged =>
      _connectivityStreamFn();

  /// Emits `true` when internet reachability becomes available and `false`
  /// when lost, distinguishing interface changes from actual reachability.
  Stream<bool> get onConnectivityChanged => _connectivityStreamFn()
      .asyncMap((_) => hasNetworkConnection(forceRefresh: true))
      .distinct();

  /// Emits whenever [hasNetworkConnection] observes a reachability transition
  /// (including checks triggered by failed IMAP/SMTP calls or manual retries).
  Stream<bool> get onReachabilityChanged =>
      _reachabilityController.stream.distinct();

  /// Invalidates the cached reachability probe result so the next check
  /// performs a fresh lookup.
  void invalidateCache() {
    _lastProbeTime = null;
    _lastKnownReachability = null;
  }

  void _emitReachability(bool online) {
    if (_lastKnownReachability == online) return;
    _lastKnownReachability = online;
    if (!_reachabilityController.isClosed) {
      _reachabilityController.add(online);
    }
  }

  /// Returns `true` when an active network interface is present and
  /// [probeHost] (`google.com`) resolves with a valid address.
  ///
  /// Uses a short [cacheDuration] (5s by default) when transport is active
  /// unless [forceRefresh] is `true`.
  Future<bool> hasNetworkConnection({bool forceRefresh = false}) async {
    try {
      final connectivityResult = await _checkConnectivityFn();
      final hasInterface = connectivityResult.any(
        (result) => result != ConnectivityResult.none,
      );
      if (!hasInterface) {
        _lastProbeTime = null;
        _emitReachability(false);
        return false;
      }

      if (!forceRefresh &&
          cacheDuration > Duration.zero &&
          _lastProbeTime != null &&
          _lastKnownReachability != null &&
          DateTime.now().difference(_lastProbeTime!) < cacheDuration) {
        return _lastKnownReachability!;
      }

      final result = await _lookupFn(probeHost).timeout(timeout);
      final online = result.isNotEmpty && result.first.rawAddress.isNotEmpty;
      _lastProbeTime = DateTime.now();
      _emitReachability(online);
      return online;
    } on SocketException {
      _lastProbeTime = DateTime.now();
      _emitReachability(false);
      return false;
    } on TimeoutException {
      _lastProbeTime = DateTime.now();
      _emitReachability(false);
      return false;
    } on MissingPluginException {
      rethrow;
    } catch (_) {
      _lastProbeTime = DateTime.now();
      _emitReachability(false);
      return false;
    }
  }

  /// Releases stream resources.
  void dispose() {
    _reachabilityController.close();
  }

  /// Throws [ConnectionFailure] if the device has no active internet access.
  Future<void> ensureConnected() async {
    final online = await hasNetworkConnection();
    if (!online) {
      throw const ConnectionFailure(
        message:
            'No internet connection. Please check your network and try again.',
      );
    }
  }
}
