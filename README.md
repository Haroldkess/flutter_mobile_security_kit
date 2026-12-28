![Flutter Mobile Security Kit by Harold Osuji](docs/banner.svg)

[![Flutter checks](https://github.com/Haroldkess/flutter_mobile_security_kit/actions/workflows/checks.yml/badge.svg)](https://github.com/Haroldkess/flutter_mobile_security_kit/actions/workflows/checks.yml) · [Apache 2.0](LICENSE) · [Security model](docs/security-model.md) · [Example](example/lib/main.dart)

What happens if a user backgrounds a banking app while a biometric prompt is open? A late success callback could put a sensitive screen back on display. This package invalidates the pending attempt when the session locks. A callback from that attempt cannot unlock a new session.

## Try the demo

The demo protects a fictional invoice. On an enrolled Android or iOS device, unlock it, background the app and return. It should ask again. Stay in the foreground and the demo locks after 15 seconds.

```sh
git clone https://github.com/Haroldkess/flutter_mobile_security_kit.git
cd flutter_mobile_security_kit/example
flutter pub get
flutter run
```

For a **simulation** with no device authentication, run `flutter run -d chrome`. The browser demo contains only sample data. Never ship the simulation verifier in a real app.

## Add the package

The initial version is distributed through GitHub. Add the following to your app’s pubspec and run `flutter pub get`.

```yaml
dependencies:
  flutter_mobile_security_kit:
    git:
      url: https://github.com/Haroldkess/flutter_mobile_security_kit.git
      ref: v0.1.0
```

### Protect a screen

Import `package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart`. Create the controller once in your widget state and dispose it when that state is removed.

```dart
late final session = SessionLock(
  lifetime: const Duration(minutes: 2),
  verify: () => verifyBiometrics(reason: 'View your account'),
);

@override
Widget build(BuildContext context) => SessionGate(
  session: session,
  locked: (_) => Center(
    child: FilledButton(
      onPressed: session.verifying || !session.active ? null : session.unlock,
      child: const Text('Unlock'),
    ),
  ),
  content: (_) => const Text('Protected account view'),
);

@override
void dispose() {
  session.dispose();
  super.dispose();
}
```

Wrap the full protected navigation subtree. The gate removes it on inactivity, so keep any state you need to retain outside the screen. Call `session.lock()` explicitly on logout.

### Check the destination before reading a token

```dart
final vault = TokenVault(key: 'account.current.access');
final api = BearerPolicy(Uri.parse('https://api.example.com'));
final target = Uri.parse('https://api.example.com/orders');

await vault.save(accessToken); // A short-lived user token from your server.
final headers = await api.headers(target, vault.read);
// Use headers only with target. Disable automatic redirects on your client.
await vault.clear(); // On sign-out.
```

The origin check compares the HTTPS host and effective port before calling the token reader. It does not send requests. Storage and the session gate are independent. Check authorization on the server for every protected operation.

## Explore the implementation

| Component | Behavior |
| --- | --- |
| [SessionLock and SessionGate](lib/src/session.dart) | Start locked, reject concurrent prompts, mask on inactivity and lock in the background. |
| [TokenVault and BearerPolicy](lib/src/tokens.dart) | Store one token per key, reject malformed bearer values and check HTTPS origins. |
| [Regression tests](test/flutter_mobile_security_kit_test.dart) | Exercise expiry, cancellation, late callbacks, account isolation and lookalike hosts. |

## Development

Use a current Flutter stable SDK. The package targets Dart 3.10+ and Flutter 3.38+. Resolve the example dependencies separately if your SDK requires it.

```sh
flutter pub get
(cd example && flutter pub get)
flutter analyze
flutter test
(cd example && flutter test --dart-define=SIMULATE=true)
```

See the [platform checklist](example/README.md) before integrating [local_auth](https://pub.dev/packages/local_auth) and [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage). This is an early reference implementation with [documented limitations](docs/security-model.md). It has not undergone an independent security audit.

[Report a security issue privately](SECURITY.md) · [Harold Osuji](https://github.com/Haroldkess) · [Portfolio](https://portfolio-ef18c.web.app/)
