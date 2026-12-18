import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/core/theme/app_theme.dart';
import 'package:mail_forge/features/compose/domain/entities/email_recipient.dart';
import 'package:mail_forge/features/compose/presentation/widgets/recipient_chip_field.dart';

void main() {
  group('RecipientChipField', () {
    testWidgets('commits recipients via comma, semicolon, and Enter and deletes chips', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final added = <String>[];
      final removed = <EmailRecipient>[];

      var recipients = <EmailRecipient>[
        const EmailRecipient(
          emailAddress: 'alice@example.com',
          displayName: 'Alice',
        ),
        const EmailRecipient(emailAddress: 'plain@example.com'),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => RecipientChipField(
                label: 'To',
                recipients: recipients,
                controller: controller,
                onAddRecipient: (raw) {
                  if (raw == 'invalid') return false;
                  added.add(raw);
                  setState(() {
                    recipients = [
                      ...recipients,
                      EmailRecipient(emailAddress: raw),
                    ];
                  });
                  return true;
                },
                onRemoveRecipient: (r) {
                  removed.add(r);
                  setState(() {
                    recipients = recipients
                        .where((e) => e.emailAddress != r.emailAddress)
                        .toList();
                  });
                },
              ),
            ),
          ),
        ),
      );

      // Renders displayName when present and emailAddress when null
      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('plain@example.com'), findsOneWidget);

      // Comma commit clears controller
      await tester.enterText(find.byType(TextField), 'bob@example.com,');
      await tester.pump();
      expect(added, ['bob@example.com']);
      expect(controller.text, isEmpty);

      // Semicolon commit clears controller
      await tester.enterText(find.byType(TextField), 'carol@example.com;');
      await tester.pump();
      expect(added, ['bob@example.com', 'carol@example.com']);
      expect(controller.text, isEmpty);

      // Enter (submitted) commit clears controller
      await tester.enterText(find.byType(TextField), 'dan@example.com');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(added.last, 'dan@example.com');
      expect(controller.text, isEmpty);

      // Invalid input keeps controller text intact
      await tester.enterText(find.byType(TextField), 'invalid');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(controller.text, 'invalid');

      // Delete first chip
      await tester.tap(find.byIcon(Icons.clear).first);
      await tester.pump();
      expect(removed.map((r) => r.emailAddress), ['alice@example.com']);
      expect(find.text('Alice'), findsNothing);
    });
  });
}
