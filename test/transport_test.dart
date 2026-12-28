// Avoid Flutter's test HTTP override. This is a real loopback TLS connection.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';
import 'package:flutter_mobile_security_kit/pinned_transport.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  late HttpServer server;
  late String pin;
  late SecurityContext trust;
  late BearerPolicy api;
  final destinations = <String>[];
  setUpAll(() async {
    temp = await Directory.systemTemp.createTemp('kit-tls-');
    final key = '${temp.path}/key.pem', crt = '${temp.path}/cert.pem';
    Future<void> generate(List<String> args) async {
      final cmd = await Process.run(
        'openssl',
        args,
        workingDirectory: temp.path,
      );
      expect(cmd.exitCode, 0, reason: cmd.stderr as String);
    }

    await generate([
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-days',
      '2',
      '-subj',
      '/CN=Kit Test Root',
      '-addext',
      'basicConstraints=critical,CA:TRUE',
      '-keyout',
      'ca.key',
      '-out',
      'ca.pem',
    ]);
    await generate([
      'req',
      '-new',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-subj',
      '/CN=127.0.0.1',
      '-keyout',
      key,
      '-out',
      'server.csr',
    ]);
    await File('${temp.path}/ext').writeAsString(
      'subjectAltName=IP:127.0.0.1,DNS:localhost\nextendedKeyUsage=serverAuth\nbasicConstraints=CA:FALSE\n',
    );
    await generate([
      'x509',
      '-req',
      '-in',
      'server.csr',
      '-CA',
      'ca.pem',
      '-CAkey',
      'ca.key',
      '-CAcreateserial',
      '-days',
      '1',
      '-sha256',
      '-extfile',
      'ext',
      '-out',
      crt,
    ]);
    final pem = await File(crt).readAsLines();
    pin = base64Encode(
      sha256
          .convert(base64Decode(pem.where((l) => !l.startsWith('-')).join()))
          .bytes,
    );
    trust = SecurityContext()..setTrustedCertificates('${temp.path}/ca.pem');
    server = await HttpServer.bindSecure(
      InternetAddress.loopbackIPv4,
      0,
      SecurityContext()
        ..useCertificateChain(crt)
        ..usePrivateKey(key),
    );
    api = BearerPolicy(Uri.parse('https://127.0.0.1:${server.port}'));
    server.listen((req) async {
      destinations.add(req.uri.path);
      final r = req.response;
      r.headers.contentType = ContentType.json;
      switch (req.uri.path) {
        case '/transfer':
          final ok =
              req.headers.value('authorization') == 'Bearer synthetic' &&
              req.headers.value('x-firebase-appcheck') == 'app-proof' &&
              req.headers.value('x-step-up-grant') == 'grant-transfer' &&
              await utf8.decoder.bind(req).join() == '{"id":42}';
          r.statusCode = ok ? 200 : 403;
          r.write(jsonEncode({'accepted': ok}));
        case '/redirect':
          r.statusCode = 302;
          r.headers.set('Location', '/leak');
        case '/bad':
          r.write('[]');
        case '/slow':
          await Future<void>.delayed(const Duration(milliseconds: 300));
        default:
          r.write(
            jsonEncode({
              'revision': 1,
              'minimumBuild': 2,
              'maintenance': false,
              'disabled': ['payments'],
              'expiresAt': '2030-01-01T00:00:00Z',
            }),
          );
      }
      await r.close();
    }, onError: (Object _) {});
  });
  tearDownAll(() async {
    await server.close(force: true);
    await temp.delete(recursive: true);
  });
  setUp(destinations.clear);
  final wrong = base64Encode(List.filled(32, 0));
  PinnedTransport client({
    Set<String>? pins,
    int limit = 2048,
    Duration timeout = const Duration(seconds: 5),
  }) => PinnedTransport(
    api: api,
    pins: pins ?? {pin},
    context: trust,
    maxBytes: limit,
    timeout: timeout,
  );
  Uri path(String p) => api.origin.resolve(p);
  test('accepts a rotation backup and parses the policy', () async {
    final p = await client(pins: {wrong, pin}).fetchPolicy(path('/policy'));
    expect(p.disabled, contains('payments'));
    expect(destinations, ['/policy']);
  });
  test(
    'pinned POST validates user, app and second factor on the server',
    () async {
      var reads = 0;
      final kit = SecurityKit(
        profile: SecurityProfile.fintech,
        build: 10,
        policy: ReleasePolicy(
          revision: 1,
          minimumBuild: 1,
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
        ),
        api: api,
        readToken: () async {
          reads++;
          return 'synthetic';
        },
        verify: () async => true,
        shield: (_) async {},
        inspect: () async => DeviceRisk.notDetected,
        secondFactorGrant: (f) async => 'grant-$f',
        appCheckToken: () async => 'app-proof',
      );
      addTearDown(kit.dispose);
      kit.session.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(await kit.unlock(), true);
      await expectLater(
        client(pins: {wrong}).send(
          path('/transfer'),
          kit: kit,
          feature: 'transfer',
          body: {'id': 42},
        ),
        throwsA(isA<HandshakeException>()),
      );
      expect(reads, 0);
      expect(destinations, isEmpty);
      expect(
        await client().send(
          path('/transfer'),
          kit: kit,
          feature: 'transfer',
          body: {'id': 42},
        ),
        {'accepted': true},
      );
      expect(reads, 1);
      await expectLater(
        client().send(
          path('/transfer'),
          kit: kit,
          feature: 'wrong',
          body: {'id': 42},
        ),
        throwsA(isA<HttpException>()),
      );
    },
  );
  test('wrong pin sends no HTTP request', () async {
    await expectLater(
      client(pins: {wrong}).fetchPolicy(path('/policy')),
      throwsA(isA<HandshakeException>()),
    );
    expect(destinations, isEmpty);
  });
  test('a matching pin cannot replace certificate trust', () async {
    await expectLater(
      PinnedTransport(api: api, pins: {pin}).fetchPolicy(path('/policy')),
      throwsA(isA<HandshakeException>()),
    );
    expect(destinations, isEmpty);
  });
  test('rejects invalid or empty pin sets', () {
    for (final pins in [
      <String>{},
      {'xxx'},
    ]) {
      expect(() => client(pins: pins), throwsFormatException);
    }
  });
  test('cross origin requests fail locally', () async {
    await expectLater(
      client().fetchPolicy(Uri.parse('https://example.invalid')),
      throwsStateError,
    );
    expect(destinations, isEmpty);
  });
  test('redirect never reaches the next route', () async {
    await expectLater(
      client().fetchPolicy(path('/redirect')),
      throwsA(isA<HttpException>()),
    );
    expect(destinations, ['/redirect']);
  });
  test('bounds response size and validates JSON shape', () async {
    await expectLater(
      client(limit: 5).fetchPolicy(path('/policy')),
      throwsFormatException,
    );
    await expectLater(
      client().fetchPolicy(path('/bad')),
      throwsFormatException,
    );
  });
  test('bounds slow responses', () async {
    await expectLater(
      client(
        timeout: const Duration(milliseconds: 100),
      ).fetchPolicy(path('/slow')),
      throwsA(isA<TimeoutException>()),
    );
  });
}
