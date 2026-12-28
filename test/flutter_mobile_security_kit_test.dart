import 'dart:async';
import 'package:flutter/widgets.dart';
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SessionLock make(Future<bool> Function() verify) {
    final lock = SessionLock(
      verify: verify,
      lifetime: const Duration(seconds: 5),
    );
    lock.didChangeAppLifecycleState(AppLifecycleState.resumed);
    addTearDown(lock.dispose);
    return lock;
  }

  test('rejects a nonpositive session', () {
    expect(
      () => SessionLock(verify: () async => true, lifetime: Duration.zero),
      throwsArgumentError,
    );
  });
  testWidgets('protected content is built only after success, then expires', (
    tester,
  ) async {
    final s = make(() async => true);
    var builds = 0;
    await tester.pumpWidget(
      SessionGate(
        session: s,
        locked: (_) => const SizedBox(),
        content: (_) {
          builds++;
          return const SizedBox(key: Key('secret'));
        },
      ),
    );
    expect(builds, 0);
    expect(await s.unlock(), true);
    await tester.pump();
    expect(find.byKey(const Key('secret')), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.byKey(const Key('secret')), findsNothing);
    expect(s.unlocked, false);
  });
  test('denial and platform exception fail closed', () async {
    for (final check in <Future<bool> Function()>[
      () async => false,
      () async => throw Exception(),
    ]) {
      final s = make(check);
      expect(await s.unlock(), false);
      expect(s.unlocked, false);
      expect(s.verifying, false);
    }
  });
  test('overlapping prompts and stale success after manual lock', () async {
    final result = Completer<bool>();
    final s = make(() => result.future);
    final first = s.unlock();
    expect(await s.unlock(), false);
    s.lock();
    result.complete(true);
    expect(await first, false);
  });
  test('disposed session ignores late results', () async {
    final result = Completer<bool>();
    final s = SessionLock(verify: () => result.future)
      ..didChangeAppLifecycleState(AppLifecycleState.resumed);
    final first = s.unlock();
    s.dispose();
    result.complete(true);
    expect(await first, false);
  });
  for (final state in [
    AppLifecycleState.hidden,
    AppLifecycleState.paused,
    AppLifecycleState.detached,
  ]) {
    test('rejects an old prompt after $state', () async {
      final result = Completer<bool>();
      final s = make(() => result.future);
      final first = s.unlock();
      s.didChangeAppLifecycleState(state);
      s.didChangeAppLifecycleState(AppLifecycleState.resumed);
      result.complete(true);
      expect(await first, false);
      expect(s.unlocked, false);
    });
  }
  testWidgets('inactive masks content and background revokes access', (
    tester,
  ) async {
    final s = make(() async => true);
    expect(await s.unlock(), true);
    s.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(s.unlocked, false);
    s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(s.unlocked, true);
    s.didChangeAppLifecycleState(AppLifecycleState.paused);
    s.didChangeAppLifecycleState(AppLifecycleState.resumed);
    expect(s.unlocked, false);
  });
  final origin = BearerPolicy(Uri.parse('https://api.example.test'));
  test('rejects insecure or ambiguous configuration', () {
    for (final u in [
      'http://example.test',
      'https://example.test/path',
      'https://x@example.test',
      'https://example.test?query',
    ]) {
      expect(() => BearerPolicy(Uri.parse(u)), throwsArgumentError);
    }
  });
  test('rejects untrusted targets before reading storage', () async {
    var reads = 0;
    for (final u in [
      'http://api.example.test',
      'https://api.example.test.evil.test',
      'https://api.example.test:8080',
      'https://x@api.example.test',
      '/relative',
      'https://api.example.test/#part',
    ]) {
      await expectLater(
        origin.headers(Uri.parse(u), () async {
          reads++;
          return 'test';
        }),
        throwsStateError,
      );
    }
    expect(reads, 0);
  });
  test('rejects missing tokens and header injection', () async {
    final target = origin.origin;
    await expectLater(
      origin.headers(target, () async => null),
      throwsStateError,
    );
    await expectLater(
      origin.headers(target, () async => 'x\r\nInjected: bad'),
      throwsFormatException,
    );
  });
  test('mock vault isolates accounts, supplies header, and clears', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final vault = TokenVault(key: 'sample');
    expect(() => vault.save(''), throwsFormatException);
    await vault.save('example.test-token');
    expect(await TokenVault(key: 'other').read(), isNull);
    expect(
      await origin.headers(
        Uri.parse('https://api.example.test:443/orders'),
        vault.read,
      ),
      {'Authorization': 'Bearer example.test-token'},
    );
    await vault.clear();
    expect(await vault.read(), isNull);
  });
}
