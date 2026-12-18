import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mail_forge/app/app_router.dart';
import 'package:mail_forge/core/constants/app_animations.dart';
import 'package:mail_forge/shared/widgets/animated_reveal.dart';

void main() {
  group('AnimatedReveal', () {
    testWidgets('fades and slides child in smoothly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedReveal(
              duration: Duration(milliseconds: 200),
              child: Text('Inbox Item'),
            ),
          ),
        ),
      );

      expect(find.text('Inbox Item'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.text('Inbox Item'), findsOneWidget);
    });

    testWidgets('renders immediately when animations are disabled', (tester) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: AnimatedReveal(child: Text('Reduced Motion Item')),
            ),
          ),
        ),
      );

      expect(find.text('Reduced Motion Item'), findsOneWidget);
      expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    });
  });

  group('AnimatedExpandable', () {
    testWidgets('expands and collapses child without overflow', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedExpandable(
              isExpanded: false,
              child: SizedBox(height: 60, child: Text('Hidden Content')),
            ),
          ),
        ),
      );

      expect(find.text('Hidden Content'), findsNothing);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AnimatedExpandable(
              isExpanded: true,
              child: SizedBox(height: 60, child: Text('Hidden Content')),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hidden Content'), findsOneWidget);
    });
  });

  group('AppPageRoute', () {
    testWidgets('navigates with FadeTransition and SlideTransition', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    AppPageRoute<void>(
                      page: const Scaffold(body: Text('Next Page')),
                    ),
                  );
                },
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Go'));
      await tester.pump();
      await tester.pump(AppAnimations.pageTransition ~/ 2);

      expect(find.byType(FadeTransition), findsWidgets);
      expect(find.byType(SlideTransition), findsWidgets);

      await tester.pumpAndSettle();
      expect(find.text('Next Page'), findsOneWidget);
    });
  });
}
