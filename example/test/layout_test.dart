import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:security_kit_example/main.dart';

void main() {
  for (final size in [
    const Size(1280, 800),
    const Size(390, 844),
    const Size(880, 750),
    const Size(320, 640),
  ]) {
    testWidgets('policy reset and privacy at ${size.width}', (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpWidget(const Demo());
      await t.pumpAndSettle();
      Future<void> tap(String name) async {
        final target = find.text(name);
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      if (!const bool.fromEnvironment('SIMULATE')) {
        expect(find.text('Use biometrics'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        return;
      }
      await tap('Simulate unlock');
      await tap('Check request');
      expect(find.textContaining('permitted locally'), findsOneWidget);
      await tap('Maintenance mode');
      expect(find.textContaining('INV-024'), findsNothing);
      expect(find.textContaining('permitted locally'), findsNothing);
      await tap('Reset controls');
      expect(find.text('Simulate unlock'), findsOneWidget);
      expect(find.textContaining('INV-024'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}
