![Flutter Mobile Security Kit by Harold Osuji](https://raw.githubusercontent.com/Haroldkess/flutter_mobile_security_kit/main/doc/banner.svg)

# Flutter Mobile Security Kit

**Created and maintained by [Harold Osuji](https://github.com/Haroldkess)**

Senior Mobile Engineer specialising in mobile security and AI systems. Founder of [VigorTech](https://vigortech.org/).

[Portfolio](https://portfolio-ef18c.web.app/) · [pub.dev](https://pub.dev/packages/flutter_mobile_security_kit) · [Checks](https://github.com/Haroldkess/flutter_mobile_security_kit/actions/workflows/checks.yml) · [Example](https://github.com/Haroldkess/flutter_mobile_security_kit/tree/main/example) · [Security model](https://github.com/Haroldkess/flutter_mobile_security_kit/blob/main/doc/security-model.md) · [Apache 2.0](https://github.com/Haroldkess/flutter_mobile_security_kit/blob/main/LICENSE)

Protect a sensitive Flutter screen, lock it when the app goes into the background and check permissions again before sending a request. If a biometric prompt finishes after logout, its result cannot reopen the session.

**Beta for Android and iOS.** Requires Dart 3.12+, Flutter 3.44+, Android API 24+ or iOS 15+. Review the security model and test your devices before adopting it. The package has not undergone an independent security audit.

## [Try the interactive demo](https://portfolio-ef18c.web.app/security-kit/)

Unlock a sample invoice, then enable maintenance. The invoice disappears. Restore access and try again. The browser simulates device authentication using fictional data.

Published by [vigortech.org](https://pub.dev/publishers/vigortech.org).

## Install the beta

```yaml
dependencies:
  flutter_mobile_security_kit: 0.2.0-beta.3
```

Run `flutter pub get`. On Android use FlutterFragmentActivity, an AppCompat launch theme and the USE_BIOMETRIC permission. Add INTERNET for network calls and exclude secure preferences from backup. On iOS add NSFaceIDUsageDescription and configure Keychain Sharing for your own app group as needed. Compare the [Android](https://github.com/Haroldkess/flutter_mobile_security_kit/tree/main/example/android/app/src/main) and [iOS](https://github.com/Haroldkess/flutter_mobile_security_kit/tree/main/example/ios/Runner) projects.

## Protect a screen

Create one kit per signed-in account after Flutter binding initialization. Pass a trusted release policy, your installed build number and a token provider.

```dart
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';

SecurityKit createKit(ReleasePolicy policy, int build, TokenVault vault) {
  return SecurityKit(
    profile: SecurityProfile.standard,
    build: build,
    policy: policy,
    api: BearerPolicy(Uri.parse('https://api.example.com')),
    readToken: vault.read,
    verify: () => verifyBiometrics(reason: 'View this invoice'),
  );
}
```

Use `SessionGate(session: kit.session, locked: buildUnlock, content: buildInvoice)` with two widget builders. Call `await kit.unlock()` from a button after the first frame. Handle a false result by keeping the gate closed. Choose `verifyDeviceOwner` to allow OS credential fallback. For keyboard-only interaction, call `kit.session.interaction()` on genuine activity. Call `kit.session.lock()` at logout, clear the account's vault, revoke access on your backend and dispose the kit.

| Profile | Maximum / idle time | Unknown device | App Check and second factor |
| --- | --- | --- | --- |
| Standard | 10 min / 3 min | Allowed | Optional |
| Fintech | 2 min / 45 s | Blocked | Required |
| Enterprise | 15 min / 5 min | Blocked | Required |

All three enable Android window protection or an iOS app-switcher cover and block detected risk. The names describe defaults and imply no compliance certification. Inspect `kit.configuration` and subscribe to `kit.events` for local diagnostics.

## Protect an API call

Import `package:flutter_mobile_security_kit/pinned_transport.dart` on mobile. Configure `PinnedTransport(api: api, pins: {currentPin, backupPin})` using the same BearerPolicy. Fetch the initial policy with `await transport.fetchPolicy(origin.resolve('/policy'))`. Apply newer revisions with `kit.update(next)`. Each update locks the session. Handle maintenance, disabled actions, minimum builds and expired policy before prompting.

```dart
final result = await transport.send(
  origin.resolve('/invoice'),
  kit: kit,
  feature: 'invoice',
);
```

The transport checks normal TLS trust and a base64 SHA-256 digest of the entire DER leaf certificate on the connection used for the request. Deploy a backup pin before certificate renewal. Redirects are disabled. A pin mismatch, timeout, non-success status or invalid JSON fails the call. Discard results if the account changes. Using `kit.authorize` directly leaves TLS and redirect handling to your HTTP client.

## Connect identity services

For the stricter profiles provide `appCheckToken` and `secondFactorGrant` callbacks. The host owns sign-in, enrollment and recovery. With [Firebase App Check](https://firebase.google.com/docs/app-check/flutter/default-providers), register the mobile apps, activate Play Integrity and App Attest in your host, then pass `() => FirebaseAppCheck.instance.getToken()`. Supply your signed-in user's ID token through `readToken`. Never include Admin credentials in Flutter.

The [reference server](https://github.com/Haroldkess/flutter_mobile_security_kit/tree/main/server) checks a recent MFA sign-in for a read-only invoice. Its second-factor callback should return a fresh Firebase ID token following MFA. For mutations, issue a single-use grant bound to the exact operation and verify it server-side. The client cannot prove permissions independently.

## Try it locally

```sh
git clone https://github.com/Haroldkess/flutter_mobile_security_kit.git
cd flutter_mobile_security_kit
flutter pub get
flutter test
cd example
flutter pub get
flutter run -d chrome --dart-define=SIMULATE=true
```

The browser demo simulates native controls. Use a physical enrolled phone without the simulation flag to exercise real prompts. See the [device checklist](https://github.com/Haroldkess/flutter_mobile_security_kit/blob/main/example/README.md) and [private reporting instructions](https://github.com/Haroldkess/flutter_mobile_security_kit/blob/main/SECURITY.md).
