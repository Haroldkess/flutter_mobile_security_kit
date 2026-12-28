import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// An advisory local observation, never an attestation.
enum DeviceRisk {
  /// No known indicator was observed.
  notDetected,

  /// One or more root or jailbreak indicators were observed.
  detected,

  /// The check did not complete or is unsupported.
  unknown,
}

/// Platform controls scoped to the current Flutter activity or scene.
abstract final class DeviceProtection {
  static const _channel = MethodChannel('org.vigortech/security');

  /// Android secure window or iOS app-switcher cover. Call after first frame.
  /// Throws on an unavailable window. Use a single owner per Flutter engine.
  static Future<void> shield(bool enabled) =>
      _channel.invokeMethod<void>('shield', enabled);

  /// Returns unknown on unsupported targets and platform failures.
  static Future<DeviceRisk> inspect() async {
    try {
      final value = await _channel.invokeMethod<bool>('risk');
      return switch (value) {
        true => DeviceRisk.detected,
        false => DeviceRisk.notDetected,
        null => DeviceRisk.unknown,
      };
    } on Exception {
      return DeviceRisk.unknown;
    }
  }
}

/// Requests OS authentication, allowing the device PIN, pattern or password.
/// This does not implement an application PIN or a server second factor.
Future<bool> verifyDeviceOwner({required String reason}) =>
    LocalAuthentication().authenticate(localizedReason: reason);
