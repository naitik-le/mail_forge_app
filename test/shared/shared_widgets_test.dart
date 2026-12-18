import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/shared/widgets/widgets.dart';

void main() {
  group('Shared widgets', () {
    testWidgets('AppButton supports primary, secondary, icon, expand, and loading', (
      tester,
    ) async {
      var taps = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Column(
              children: [
                AppButton(
                  label: 'Primary',
                  icon: Icons.send,
                  expand: true,
                  onPressed: () => taps++,
                ),
                AppButton(
                  label: 'Secondary',
                  variant: AppButtonVariant.secondary,
                  onPressed: () => taps++,
                ),
                AppButton(
                  label: 'Loading',
                  isLoading: true,
                  onPressed: () => taps++,
                ),
              ],
            ),
          ),
        ),
      );

      await tester.tap(find.text('Primary'));
      await tester.tap(find.text('Secondary'));
      expect(taps, 2);
      expect(find.byType(CustomLoader), findsOneWidget);
    });

    testWidgets('AppCard, AppTextField, NoDataWidget, SectionHeader, and AppLogo render', (
      tester,
    ) async {
      var cardTapped = false;
      var actionTapped = false;
      String? typed;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  const AppLogo(showTitle: true),
                  SectionHeader(
                    title: 'Section Title',
                    subtitle: 'Section Subtitle',
                    trailing: const Text('Trail'),
                  ),
                  AppCard(
                    onTap: () => cardTapped = true,
                    child: const Text('Card Body'),
                  ),
                  AppTextField(
                    label: 'Field Label',
                    hintText: 'Field Hint',
                    onChanged: (v) => typed = v,
                  ),
                  NoDataWidget(
                    icon: Icons.inbox,
                    title: 'Nothing Here',
                    subtitle: 'No items available',
                    actionLabel: 'Retry',
                    actionIcon: Icons.refresh,
                    onAction: () => actionTapped = true,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(find.text('Mail Forge'), findsOneWidget);
      expect(find.bySemanticsLabel('MailForge logo'), findsOneWidget);
      expect(find.text('Section Title'), findsOneWidget);
      expect(find.text('Section Subtitle'), findsOneWidget);
      expect(find.text('Trail'), findsOneWidget);

      await tester.tap(find.text('Card Body'));
      expect(cardTapped, isTrue);

      await tester.enterText(find.byType(TextFormField), 'hello');
      expect(typed, 'hello');

      await tester.tap(find.text('Retry'));
      expect(actionTapped, isTrue);
    });
  });
}
