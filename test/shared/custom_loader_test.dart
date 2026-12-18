import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/shared/widgets/custom_loader.dart';

void main() {
  testWidgets('CustomLoader renders default, inline, and badge variants', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              CustomLoader(message: 'Loading mail...'),
              CustomLoader.inline(),
              CustomLoader.badge(message: 'Syncing'),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsNWidgets(3));
    expect(find.text('Loading mail...'), findsOneWidget);
    expect(find.text('Syncing'), findsOneWidget);
  });

  testWidgets('CustomLoaderOverlay blocks taps behind glassmorphism overlay', (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomLoaderOverlay(
            isLoading: true,
            message: 'Please wait...',
            child: Center(
              child: ElevatedButton(
                onPressed: () => tapped = true,
                child: const Text('Behind Button'),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.byType(BackdropFilter), findsAtLeastNWidgets(1));
    expect(find.text('Please wait...'), findsOneWidget);

    await tester.tap(find.text('Behind Button'), warnIfMissed: false);
    await tester.pump();
    expect(tapped, isFalse);
  });
}
