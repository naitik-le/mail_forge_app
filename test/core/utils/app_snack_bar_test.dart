import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_colors.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/core/utils/app_snack_bar.dart';
import 'package:mail_forge/core/utils/app_snack_bar_type.dart';

void main() {
  Widget wrapWithScaffold(void Function(BuildContext context) onPressed) {
    return MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () => onPressed(context),
              child: const Text('Trigger'),
            ),
          ),
        ),
      ),
    );
  }

  group('AppSnackBar', () {
    testWidgets('renders success snackbar with success color and icon', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapWithScaffold(
          (context) =>
              AppSnackBar.showSuccess(context, message: 'Account connected'),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();

      expect(find.text('Account connected'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.success);
    });

    testWidgets('renders error snackbar with theme error color and icon', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapWithScaffold(
          (context) =>
              AppSnackBar.showError(context, message: 'Authentication failed'),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();

      expect(find.text('Authentication failed'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppTheme.light.colorScheme.error);
    });

    testWidgets('renders warning snackbar with warning color and icon', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        wrapWithScaffold(
          (context) => AppSnackBar.show(
            context,
            message: 'TLS check recommended',
            type: AppSnackBarType.warning,
          ),
        ),
      );

      await tester.tap(find.text('Trigger'));
      await tester.pump();

      expect(find.text('TLS check recommended'), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

      final snackBar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snackBar.backgroundColor, AppColors.warning);
    });
  });
}
