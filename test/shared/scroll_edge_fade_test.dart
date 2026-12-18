import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mail_forge/shared/widgets/scroll_edge_fade.dart';

void main() {
  testWidgets('ScrollEdgeFade applies bottom fade at top, both in middle, and top fade at bottom', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    final longText = List.generate(40, (i) => 'Line $i of long email body').join('\n');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 150,
            child: ScrollEdgeFade(
              child: SingleChildScrollView(
                controller: controller,
                child: Text(longText),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // At top with overflow -> ShaderMask active
    expect(find.byType(ShaderMask), findsOneWidget);

    // Scroll to middle -> ShaderMask active
    controller.jumpTo(controller.position.maxScrollExtent / 2);
    await tester.pumpAndSettle();
    expect(find.byType(ShaderMask), findsOneWidget);

    // Scroll to bottom -> ShaderMask active (top fade only)
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.byType(ShaderMask), findsOneWidget);
  });

  testWidgets('ScrollEdgeFade omits ShaderMask when content does not overflow', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: ScrollEdgeFade(
              child: SingleChildScrollView(
                child: Text('Short body'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(ShaderMask), findsNothing);
  });
}
