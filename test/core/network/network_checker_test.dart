import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/errors/email_failure.dart';
import 'package:mail_forge/core/network/network_checker.dart';

void main() {
  group('NetworkChecker', () {
    test(
      'returns true when connectivity is active and google.com resolves',
      () async {
        String? lookedUpHost;
        final checker = NetworkChecker(
          checkConnectivityFn: () async => [ConnectivityResult.wifi],
          lookupFn: (host) async {
            lookedUpHost = host;
            return [InternetAddress('8.8.8.8')];
          },
        );

        expect(await checker.hasNetworkConnection(), isTrue);
        expect(lookedUpHost, 'google.com');
        await expectLater(checker.ensureConnected(), completes);
      },
    );

    test(
      'returns false when connectivity is none without performing DNS lookup',
      () async {
        var lookupCalled = false;
        final checker = NetworkChecker(
          checkConnectivityFn: () async => [ConnectivityResult.none],
          lookupFn: (_) async {
            lookupCalled = true;
            return [InternetAddress('8.8.8.8')];
          },
        );

        expect(await checker.hasNetworkConnection(), isFalse);
        expect(lookupCalled, isFalse);
        await expectLater(
          checker.ensureConnected(),
          throwsA(isA<ConnectionFailure>()),
        );
      },
    );

    test(
      'returns false on SocketException or TimeoutException during lookup',
      () async {
        final socketFail = NetworkChecker(
          checkConnectivityFn: () async => [ConnectivityResult.wifi],
          lookupFn: (_) async => throw const SocketException('No internet'),
        );
        expect(await socketFail.hasNetworkConnection(), isFalse);

        final timeoutFail = NetworkChecker(
          checkConnectivityFn: () async => [ConnectivityResult.mobile],
          lookupFn: (_) async => throw TimeoutException('Timed out'),
        );
        expect(await timeoutFail.hasNetworkConnection(), isFalse);
      },
    );

    test(
      'caches reachability within cacheDuration and bypasses on invalidateCache or forceRefresh',
      () async {
        var lookupCalls = 0;
        final checker = NetworkChecker(
          checkConnectivityFn: () async => [ConnectivityResult.wifi],
          lookupFn: (_) async {
            lookupCalls++;
            return [InternetAddress('8.8.8.8')];
          },
        );
        addTearDown(checker.dispose);

        expect(await checker.hasNetworkConnection(), isTrue);
        expect(await checker.hasNetworkConnection(), isTrue);
        expect(lookupCalls, 1);

        expect(await checker.hasNetworkConnection(forceRefresh: true), isTrue);
        expect(lookupCalls, 2);

        checker.invalidateCache();
        expect(await checker.hasNetworkConnection(), isTrue);
        expect(lookupCalls, 3);
      },
    );
  });
}
