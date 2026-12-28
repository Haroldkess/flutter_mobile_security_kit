import "package:flutter/widgets.dart";
import 'package:flutter_test/flutter_test.dart';
import 'package:security_kit_example/main.dart';

void main() {
  testWidgets('demo hides the invoice on launch', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpWidget(const Demo());
    expect(find.text('Session locked'), findsOneWidget);
    expect(find.textContaining('INV-024'), findsNothing);
    if (find.text('Simulate unlock').evaluate().isNotEmpty) {
      await tester.tap(find.text('Simulate unlock'));
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-024'), findsOneWidget);
      await tester.tap(find.text('Lock now'));
      await tester.pumpAndSettle();
      expect(find.textContaining('INV-024'), findsNothing);
    }
  });
}
