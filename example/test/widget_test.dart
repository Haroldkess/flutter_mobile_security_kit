import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:security_kit_example/main.dart';

void main() {
  Future<void> start(WidgetTester t) async {
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpWidget(const Demo());
  }

  Future<void> tap(WidgetTester t, String label) async {
    final target = find.text(label);
    await t.ensureVisible(target);
    await t.pumpAndSettle();
    await t.tap(target);
    await t.pumpAndSettle();
  }

  testWidgets('initial content stays private', (t) async {
    await start(t);
    expect(find.text('Session locked'), findsOneWidget);
    expect(find.textContaining('INV-024'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });
  if (const bool.fromEnvironment('SIMULATE')) {
    testWidgets('manual lock removes the invoice', (t) async {
      await start(t);
      await tap(t, 'Simulate unlock');
      expect(find.textContaining('INV-024'), findsOneWidget);
      await tap(t, 'Lock now');
      expect(find.textContaining('INV-024'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
    testWidgets(
      'policy switches enforce maintenance, build and feature gates',
      (t) async {
        await start(t);
        await tap(t, 'Maintenance mode');
        expect(find.text('Maintenance'), findsOneWidget);
        await tap(t, 'Maintenance mode');
        await tap(t, 'Require build 11');
        expect(find.text('Update required'), findsOneWidget);
        await tap(t, 'Require build 11');
        await tap(t, 'Pause invoice requests');
        await tap(t, 'Simulate unlock');
        await tap(t, 'Check request');
        expect(find.text('Invoice requests are blocked.'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
      },
    );
    testWidgets('small screens and large type preserve the unlock action', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await start(t);
      await tap(t, 'Simulate unlock');
      await tap(t, 'Check request');
      expect(find.textContaining('permitted locally'), findsOneWidget);
      await t.pump(const Duration(seconds: 16));
      expect(find.textContaining('INV-024'), findsNothing);
      await t.pumpWidget(const SizedBox());
    });
  }
}
