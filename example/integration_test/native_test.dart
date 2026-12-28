import 'package:flutter/material.dart'; // ignore: deprecated_member_use
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('native privacy, risk bridge and platform vault round trip', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('Local test'))),
    );
    await tester.pumpAndSettle();
    final vault = TokenVault(key: 'kit.integration.synthetic');
    try {
      await DeviceProtection.shield(true);
      final risk = await DeviceProtection.inspect();
      expect(risk, isNot(DeviceRisk.unknown));
      await vault.save('dummy.123');
      expect(await vault.read(), 'dummy.123');
      await vault.clear();
      expect(await vault.read(), isNull);
    } finally {
      await vault.clear();
      await DeviceProtection.shield(false);
    }
  });
}
