import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/core/utils/app_dialogs.dart';

void main() {
  group('AppDialogs', () {
    testWidgets('showConfirmation returns true when confirmed', (tester) async {
      bool? confirmed;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                confirmed = await AppDialogs.showConfirmation(
                  context,
                  title: 'Delete Account',
                  message: 'Are you sure?',
                  confirmLabel: 'Delete',
                  isDestructive: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Delete Account'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(confirmed, isTrue);
    });

    testWidgets('showLoading and hideLoading manage loading dialog', (tester) async {
      late BuildContext savedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              savedContext = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );

      AppDialogs.showLoading(savedContext, message: 'Syncing...');
      await tester.pump();
      expect(find.text('Syncing...'), findsOneWidget);

      AppDialogs.hideLoading(savedContext);
      await tester.pumpAndSettle();
      expect(find.text('Syncing...'), findsNothing);
    });
  });
}
