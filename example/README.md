# Invoice demo

Run `flutter pub get` here and `flutter run` on an enrolled phone. All invoice data and API credentials are synthetic. No network account is needed. The mobile demo uses device protection and biometrics. The Chrome simulation uses `flutter run -d chrome --dart-define=SIMULATE=true` and supplies a successful fake verifier. Never ship this mode.

## Device checklist

1. Confirm the invoice starts locked. Cancel authentication, then retry. Check permission denial and no enrollment separately.
2. Unlock and verify the invoice disappears after 15 seconds idle or 45 seconds with activity. Background the app during a prompt and while reading.
3. Toggle maintenance, minimum build and invoice availability. Check each denial, restore the setting and authenticate again.
4. Inspect Android capture protection and the iOS app-switcher cover. Repeat through rotation, suspend, resume and process restart.
5. On a test Android device run `flutter test integration_test/native_test.dart` to exercise the native bridge and vault. iOS simulators deliberately report unknown device risk.
6. Test a signed release with real provider credentials in staging, including rejection, expiry, account switching and certificate rotation.

For widget tests run `flutter test --dart-define=SIMULATE=true`.
