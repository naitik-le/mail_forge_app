import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/core/network/network_checker.dart';
import 'package:mail_forge/features/accounts/presentation/providers/email_core_providers.dart';
import 'package:mail_forge/shared/widgets/no_network_overlay.dart';

void main() {
  group('NoNetworkOverlay', () {
    testWidgets('shows when offline, blocks behind taps, and disappears when back online', (tester) async {
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      addTearDown(controller.close);

      var currentResults = <ConnectivityResult>[ConnectivityResult.wifi];
      final checker = NetworkChecker(
        checkConnectivityFn: () async => currentResults,
        connectivityStreamFn: () => controller.stream,
        lookupFn: (_) async => [InternetAddress('8.8.8.8')],
      );

      var behindTapped = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            networkCheckerProvider.overrideWithValue(checker),
          ],
          child: MaterialApp(
            home: NoNetworkOverlay(
              child: Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => behindTapped++,
                    child: const Text('Behind Button'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Online: overlay hidden, button tappable.
      expect(find.text('No Internet Connection'), findsNothing);
      await tester.tap(find.text('Behind Button'));
      expect(behindTapped, 1);

      // Network drops: overlay appears and blocks taps behind it.
      currentResults = [ConnectivityResult.none];
      controller.add(currentResults);
      await tester.pumpAndSettle();

      expect(find.text('No Internet Connection'), findsOneWidget);
      expect(find.text('Check Again'), findsOneWidget);

      await tester.tap(find.text('Behind Button'), warnIfMissed: false);
      expect(behindTapped, 1);

      // Network returns: overlay disappears automatically after debounce.
      currentResults = [ConnectivityResult.wifi];
      controller.add(currentResults);
      await tester.pump(const Duration(milliseconds: 650));
      await tester.pumpAndSettle();

      expect(find.text('No Internet Connection'), findsNothing);
      await tester.tap(find.text('Behind Button'));
      expect(behindTapped, 2);
    });

    testWidgets('Check Again button rechecks connectivity and dismisses overlay', (tester) async {
      var currentResults = <ConnectivityResult>[ConnectivityResult.none];
      final checker = NetworkChecker(
        checkConnectivityFn: () async => currentResults,
        connectivityStreamFn: () => const Stream.empty(),
        lookupFn: (_) async => [InternetAddress('8.8.8.8')],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            networkCheckerProvider.overrideWithValue(checker),
          ],
          child: const MaterialApp(
            home: NoNetworkOverlay(
              child: Scaffold(body: Text('Home Content')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No Internet Connection'), findsOneWidget);

      // Restore connection and tap Check Again.
      currentResults = [ConnectivityResult.mobile];
      await tester.tap(find.text('Check Again'));
      await tester.pumpAndSettle();

      expect(find.text('No Internet Connection'), findsNothing);
      expect(find.text('Home Content'), findsOneWidget);
    });
  });
}
