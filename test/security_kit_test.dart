import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final base = Uri.parse('https://service.example');
  final valid = <String, Object?>{
    'revision': 2,
    'minimumBuild': 5,
    'expiresAt': '2035-06-01T12:00:00Z',
    'maintenance': false,
    'disabled': ['transfer'],
  };
  ReleasePolicy policy([Map<String, Object?> changes = const {}]) =>
      ReleasePolicy.fromJson({...valid, ...changes});
  SecurityKit make({
    SecurityProfile profile = SecurityProfile.fintech,
    Future<bool> Function()? verify,
    Future<DeviceRisk> Function()? inspect,
    Future<void> Function(bool)? shield,
    Future<String?> Function()? token,
    Future<String?> Function()? app,
    Future<String?> Function(String)? grant,
    ReleasePolicy? release,
  }) {
    final kit = SecurityKit(
      profile: profile,
      build: 5,
      policy: release ?? policy(),
      api: BearerPolicy(base),
      readToken: token ?? () async => 'user-token',
      verify: verify ?? () async => true,
      appCheckToken: app ?? () async => 'app-proof',
      secondFactorGrant: grant ?? (name) async => 'grant-$name',
      shield: shield ?? (_) async {},
      inspect: inspect ?? () async => DeviceRisk.notDetected,
    );
    kit.session.didChangeAppLifecycleState(AppLifecycleState.resumed);
    addTearDown(kit.dispose);
    return kit;
  }

  test('release checks have explicit precedence', () {
    final p = policy();
    final now = DateTime.utc(2030);
    expect(
      p.check(feature: 'transfer', build: 4, now: now),
      ReleaseDecision.updateRequired,
    );
    expect(
      p.check(feature: 'transfer', build: 5, now: now),
      ReleaseDecision.disabled,
    );
    expect(
      p.check(feature: 'balance', build: 5, now: now),
      ReleaseDecision.allowed,
    );
    expect(
      p.check(feature: 'balance', build: 5, now: p.expiresAt),
      ReleaseDecision.expired,
    );
    expect(
      policy({
        'maintenance': true,
      }).check(feature: 'transfer', build: 1, now: now),
      ReleaseDecision.maintenance,
    );
    expect(() => p.disabled.clear(), throwsUnsupportedError);
  });
  for (final entry in <String, Object?>{
    'revision': 0,
    'minimumBuild': -1,
    'maintenance': 'true',
    'disabled': [3],
    'expiresAt': '2029-02-30T00:00:00Z',
    'extra': true,
  }.entries) {
    test('rejects malformed ${entry.key}', () {
      expect(() => policy({entry.key: entry.value}), throwsFormatException);
    });
  }
  for (final feature in ['', 'Bad Name', 'x\n', ' reports', '☁']) {
    test('rejects ambiguous operation ${feature.codeUnits}', () {
      expect(
        () => policy({
          'disabled': [feature],
        }),
        throwsFormatException,
      );
    });
  }
  test('strict profiles require both providers', () {
    for (final profile in [
      SecurityProfile.fintech,
      SecurityProfile.enterprise,
    ]) {
      expect(
        () => SecurityKit(
          profile: profile,
          build: 1,
          policy: policy(),
          api: BearerPolicy(base),
          readToken: () async => null,
          verify: () async => true,
        ),
        throwsArgumentError,
      );
    }
  });
  test(
    'successful authorization checks action before returning immutable headers',
    () async {
      final kit = make();
      expect(await kit.unlock(), true);
      final result = await kit.authorize(base, feature: 'balance');
      expect(result, {
        'X-Client-Build': '5',
        'Authorization': 'Bearer user-token',
        'X-Firebase-AppCheck': 'app-proof',
        'X-Step-Up-Grant': 'grant-balance',
      });
      expect(() => result.clear(), throwsUnsupportedError);
      await expectLater(
        kit.authorize(base, feature: 'transfer'),
        throwsStateError,
      );
    },
  );
  test('invalid origin or lock never reaches credential providers', () async {
    int reads = 0;
    final kit = make(
      app: () async {
        reads++;
        return 'app';
      },
    );
    await expectLater(
      kit.authorize(base, feature: 'balance'),
      throwsStateError,
    );
    await kit.unlock();
    await expectLater(
      kit.authorize(Uri.parse('https://malicious.invalid'), feature: 'balance'),
      throwsStateError,
    );
    expect(reads, 0);
  });
  test(
    'a stricter policy revokes sessions and cannot be rolled back',
    () async {
      final kit = make();
      await kit.unlock();
      kit.update(policy({'revision': 3, 'maintenance': true}));
      expect(kit.session.unlocked, false);
      expect(await kit.unlock(), false);
      expect(() => kit.update(policy()), throwsStateError);
      expect(kit.configuration['releaseCurrent'], false);
    },
  );
  test('lock and re-authentication invalidate pending authorization', () async {
    final entered = Completer<void>(), grant = Completer<String?>();
    final kit = make(
      grant: (_) {
        entered.complete();
        return grant.future;
      },
    );
    await kit.unlock();
    final result = kit.authorize(base, feature: 'balance');
    await entered.future;
    kit.session.lock();
    await kit.unlock();
    grant.complete('previous');
    await expectLater(result, throwsStateError);
  });
  for (final risk in [DeviceRisk.detected, DeviceRisk.unknown]) {
    test('fintech blocks $risk before prompting', () async {
      var calls = 0;
      final kit = make(
        inspect: () async => risk,
        verify: () async {
          calls++;
          return true;
        },
      );
      expect(await kit.unlock(), false);
      expect(calls, 0);
    });
  }
  test('standard permits inconclusive and blocks detected devices', () async {
    final kit = make(
      profile: SecurityProfile.standard,
      inspect: () async => DeviceRisk.unknown,
    );
    expect(await kit.unlock(), true);
    expect(
      await make(
        profile: SecurityProfile.standard,
        inspect: () async => DeviceRisk.detected,
      ).unlock(),
      false,
    );
  });
  test('native shield failure denies unlock', () async {
    expect(
      await make(
        shield: (_) async => throw PlatformException(code: 'missing'),
      ).unlock(),
      false,
    );
  });
  test(
    'rejects missing proofs, injected headers and failed token storage without echoing secrets',
    () async {
      for (final kit in [
        make(app: () async => null),
        make(grant: (_) async => 'x\r\nbad'),
        make(token: () async => throw Exception('private')),
      ]) {
        await kit.unlock();
        await expectLater(
          kit.authorize(base, feature: 'balance'),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              'Authorization rejected.',
            ),
          ),
        );
      }
    },
  );
  test('events describe transitions without credentials', () async {
    final kit = make();
    final events = <SecurityEvent>[];
    final sub = kit.events.listen(events.add);
    await kit.unlock();
    kit.session.lock();
    await Future<void>.delayed(Duration.zero);
    expect(events, [SecurityEvent.opened, SecurityEvent.locked]);
    await sub.cancel();
  });
  testWidgets('idle activity never extends the hard lifetime', (tester) async {
    final kit = make(
      profile: const SecurityProfile(
        lifetime: Duration(seconds: 8),
        idle: Duration(seconds: 5),
      ),
    );
    await kit.unlock();
    await tester.pump(const Duration(seconds: 4));
    kit.session.interaction();
    await tester.pump(const Duration(seconds: 2));
    expect(kit.session.unlocked, true);
    await tester.pump(const Duration(seconds: 2));
    expect(kit.session.unlocked, false);
    await kit.unlock();
    await tester.pump(const Duration(seconds: 5));
    expect(kit.session.unlocked, false);
  });
  testWidgets('policy expiry locks a visible screen', (tester) async {
    final kit = make(
      release: ReleasePolicy(
        revision: 1,
        minimumBuild: 1,
        expiresAt: DateTime.now().toUtc().add(const Duration(seconds: 3)),
      ),
    );
    await kit.unlock();
    await tester.pump(const Duration(seconds: 4));
    expect(kit.session.unlocked, false);
  });
  test(
    'method channel distinguishes errors, detection, and unavailable results',
    () async {
      const channel = MethodChannel('org.vigortech/security');
      final messenger = binding.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      for (final value in [false, true, null]) {
        messenger.setMockMethodCallHandler(channel, (call) async => value);
        expect(
          await DeviceProtection.inspect(),
          value == null
              ? DeviceRisk.unknown
              : value
              ? DeviceRisk.detected
              : DeviceRisk.notDetected,
        );
      }
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'unavailable'),
      );
      expect(await DeviceProtection.inspect(), DeviceRisk.unknown);
      await expectLater(
        DeviceProtection.shield(true),
        throwsA(isA<PlatformException>()),
      );
    },
  );
  test('new device risk closes an already open session', () async {
    var risk = DeviceRisk.notDetected;
    final kit = make(inspect: () async => risk);
    expect(await kit.unlock(), isTrue);
    risk = DeviceRisk.detected;
    await expectLater(
      kit.authorize(base, feature: 'balance'),
      throwsStateError,
    );
    expect(kit.session.unlocked, isFalse);
  });
}
