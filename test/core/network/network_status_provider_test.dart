import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/core/network/network_status_provider.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('NetworkStatusNotifier', () {
    test('updates online/offline state via recheck and transport events', () async {
      final transportController =
          StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(transportController.close);

      var currentConnectivity = <ConnectivityResult>[ConnectivityResult.wifi];
      var lookupShouldSucceed = true;

      final checker = NetworkChecker(
        checkConnectivityFn: () async => currentConnectivity,
        connectivityStreamFn: () => transportController.stream,
        lookupFn: (_) async {
          if (!lookupShouldSucceed) {
            throw const SocketException('Offline');
          }
          return [InternetAddress('8.8.8.8')];
        },
        cacheDuration: Duration.zero,
      );

      final container = ProviderContainer(
        overrides: [networkCheckerProvider.overrideWithValue(checker)],
      );
      addTearDown(container.dispose);

      expect(container.read(networkStatusProvider), isTrue);

      // Initial microtask recheck settles online
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(networkStatusProvider), isTrue);

      // Transport drops to none -> immediately marks offline
      currentConnectivity = [ConnectivityResult.none];
      transportController.add([ConnectivityResult.none]);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(container.read(networkStatusProvider), isFalse);

      // Transport comes back but DNS lookup still fails -> stays offline
      currentConnectivity = [ConnectivityResult.wifi];
      lookupShouldSucceed = false;
      expect(await container.read(networkStatusProvider.notifier).recheck(), isFalse);
      expect(container.read(networkStatusProvider), isFalse);

      // DNS resolves on transport restore after debounce -> transitions online
      lookupShouldSucceed = true;
      transportController.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(milliseconds: 700));
      expect(container.read(networkStatusProvider), isTrue);

      // Rebuilding via invalidate must not double-dispose AppLifecycleListener
      container.invalidate(networkStatusProvider);
      expect(container.read(networkStatusProvider), isTrue);
    });

    test('handles MissingPluginException gracefully without throwing', () async {
      final checker = NetworkChecker(
        checkConnectivityFn: () =>
            Future.error(MissingPluginException('no channel')),
        connectivityStreamFn: () =>
            Stream<List<ConnectivityResult>>.error(
              MissingPluginException('no stream'),
            ),
        cacheDuration: Duration.zero,
      );

      final container = ProviderContainer(
        overrides: [networkCheckerProvider.overrideWithValue(checker)],
      );
      addTearDown(container.dispose);

      expect(container.read(networkStatusProvider), isTrue);
      final ok = await container.read(networkStatusProvider.notifier).recheck();
      expect(ok, isTrue);
      expect(container.read(networkStatusProvider), isTrue);

      // Rebuilding via invalidate must not double-dispose AppLifecycleListener
      container.invalidate(networkStatusProvider);
      expect(container.read(networkStatusProvider), isTrue);
    });
  });
}
