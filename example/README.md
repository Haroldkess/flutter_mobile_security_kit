# Session lock demo

Run `flutter pub get` and `flutter run` in this directory on an enrolled device. No API keys, payment data or backend are needed. The sample demonstrates the session gate. The vault tests use mock storage.

- Android uses [FlutterFragmentActivity](android/app/src/main/kotlin/com/example/security_kit_example/MainActivity.kt), [USE_BIOMETRIC and disabled app backup](android/app/src/main/AndroidManifest.xml), and an [AppCompat launch theme](android/app/src/main/res/values/styles.xml).
- iOS declares the [Face ID usage description](ios/Runner/Info.plist). Configure your own signing team and unique bundle identifier when installing on a physical phone. Review Keychain permissions before using the vault.
- Chrome runs a labeled simulation. The same test mode can be enabled with `--dart-define=SIMULATE=true` for UI tests. Do not use that setting in production.

## Manual device test

1. Launch with no enrolled biometric. The invoice should stay hidden.
2. Enroll a biometric and cancel the prompt. Confirm that another attempt is possible.
3. Complete the prompt. Check that the invoice disappears after 15 seconds.
4. Unlock again, background the app and return. Confirm that a new check is required.
5. Background the app during a prompt. A late success must not reopen the invoice.
6. Repeat with the system in dark mode and with accessibility text enlargement.
