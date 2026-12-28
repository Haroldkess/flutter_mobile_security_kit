import 'dart:async';
import 'device.dart';
import 'release.dart';
import 'session.dart';
import 'tokens.dart';

/// Configuration defaults. These profiles do not certify regulatory compliance.
class SecurityProfile {
  /// Custom controls; choose deliberately which checks are mandatory.
  const SecurityProfile({
    required this.lifetime,
    required this.idle,
    this.requireKnownDevice = false,
    this.requireAppCheck = false,
    this.requireSecondFactor = false,
    this.requireShield = true,
  });

  /// Allows inconclusive device information; detected risk is always blocked.
  static const standard = SecurityProfile(
    lifetime: Duration(minutes: 10),
    idle: Duration(minutes: 3),
  );

  /// Short sessions with mandatory app and identity checks.
  static const fintech = SecurityProfile(
    lifetime: Duration(minutes: 2),
    idle: Duration(seconds: 45),
    requireKnownDevice: true,
    requireAppCheck: true,
    requireSecondFactor: true,
  );

  /// Longer sessions with mandatory app and identity checks.
  static const enterprise = SecurityProfile(
    lifetime: Duration(minutes: 15),
    idle: Duration(minutes: 5),
    requireKnownDevice: true,
    requireAppCheck: true,
    requireSecondFactor: true,
  );

  /// Maximum unlocked interval.
  final Duration lifetime;

  /// Maximum time between interactions.
  final Duration idle;

  /// Block unsupported or failed device checks.
  final bool requireKnownDevice;

  /// Require a fresh provider result for each authorization.
  final bool requireAppCheck;

  /// Require an upstream second-factor grant.
  final bool requireSecondFactor;

  /// Block unlock if the native screen control fails.
  final bool requireShield;
}

/// Events carry no request contents, identity, or secret values.
enum SecurityEvent {
  /// Unlock completed.
  opened,

  /// The session closed or a pending prompt was invalidated.
  locked,

  /// A local prompt failed.
  verificationFailed,

  /// Device policy blocked access.
  deviceBlocked,

  /// A required service was unavailable.
  unavailable,

  /// A sensitive action was rejected.
  denied,

  /// A newer release policy replaced the previous one.
  policyChanged,
}

/// Coordinates a session and the checks required before an authenticated call.
class SecurityKit {
  /// Create once per signed-in account after Flutter binding initialization.
  SecurityKit({
    required this.profile,
    required this.build,
    required ReleasePolicy policy,
    required this.api,
    required this.readToken,
    required Future<bool> Function() verify,
    this.appCheckToken,
    this.secondFactorGrant,
    this.inspect = DeviceProtection.inspect,
    this.shield = DeviceProtection.shield,
  }) {
    _policy = policy;
    if (build < 1 ||
        profile.requireAppCheck && appCheckToken == null ||
        profile.requireSecondFactor && secondFactorGrant == null) {
      throw ArgumentError('Missing required provider or invalid build.');
    }
    session = SessionLock(
      lifetime: profile.lifetime,
      idleTimeout: profile.idle,
      onLock: () => _emit(SecurityEvent.locked),
      verify: () async {
        try {
          _check('session');
          if (profile.requireShield) await shield(true);
          await _device();
          final ok = await verify();
          if (!ok) _emit(SecurityEvent.verificationFailed);
          _check('session');
          return ok;
        } on StateError {
          return false;
        } on Exception {
          _emit(SecurityEvent.unavailable);
          return false;
        }
      },
    );
    _scheduleExpiry();
  }

  /// Active security controls.
  final SecurityProfile profile;

  /// Installed build in this channel.
  final int build;

  /// Approved API origin.
  final BearerPolicy api;

  /// Read the signed-in user's bearer token.
  final Future<String?> Function() readToken;

  /// Supply Firebase App Check tokens. Verify them on your server.
  final Future<String?> Function()? appCheckToken;

  /// Obtain a short-lived server grant bound to the requested action.
  final Future<String?> Function(String feature)? secondFactorGrant;

  /// Local device check adapter.
  final Future<DeviceRisk> Function() inspect;

  /// Screen privacy adapter. Use one owner per window.
  final Future<void> Function(bool) shield;

  /// Pass to SessionGate to protect the widget subtree.
  late final SessionLock session;
  late ReleasePolicy _policy;
  final _events = StreamController<SecurityEvent>.broadcast();
  bool _closed = false;
  Timer? _expiry;
  void _scheduleExpiry() {
    _expiry?.cancel();
    final remaining = _policy.expiresAt.difference(DateTime.now());
    if (remaining > Duration.zero) {
      _expiry = Timer(remaining, () {
        if (!_closed) session.lock();
      });
    }
  }

  /// Subscribe before calling unlock to see local security events.
  Stream<SecurityEvent> get events => _events.stream;
  void _emit(SecurityEvent e) {
    if (!_closed) _events.add(e);
  }

  /// Current decision, independent of user authentication.
  ReleaseDecision decision(String feature) =>
      _policy.check(build: build, feature: feature);

  /// Replace a policy, invalidating outstanding work and prior unlocks.
  void update(ReleasePolicy next) {
    if (_closed || next.revision <= _policy.revision) {
      throw StateError('Stale policy or closed kit.');
    }
    _policy = next;
    session.lock();
    _emit(SecurityEvent.policyChanged);
  }

  /// Open the local session; remote grants are requested per operation.
  Future<bool> unlock() async {
    final ok = await session.unlock();
    if (ok) _emit(SecurityEvent.opened);
    return ok;
  }

  void _check(String feature) {
    if (_closed ||
        decision('session') != ReleaseDecision.allowed ||
        decision(feature) != ReleaseDecision.allowed) {
      _emit(SecurityEvent.denied);
      throw StateError('Release policy denied access.');
    }
  }

  Future<void> _device() async {
    final result = await inspect();
    if (result == DeviceRisk.detected ||
        result == DeviceRisk.unknown && profile.requireKnownDevice) {
      if (session.unlocked) session.lock();
      _emit(SecurityEvent.deviceBlocked);
      throw StateError('Device policy denied access.');
    }
  }

  /// Builds headers after all configured checks. Discard immediately after use.
  /// Disable redirects. Never reuse a header map on another request.
  Future<Map<String, String>> authorize(
    Uri target, {
    required String feature,
  }) async {
    final epoch = session.generation;
    void guard() {
      _check(feature);
      if (!api.allows(target) ||
          !session.unlocked ||
          session.generation != epoch) {
        throw StateError('Session or target rejected.');
      }
    }

    try {
      guard();
      await _device();
      guard();
      final headers = <String, String>{'X-Client-Build': build.toString()};
      if (appCheckToken != null) {
        headers['X-Firebase-AppCheck'] = validatedToken(await appCheckToken!());
        guard();
      }
      if (secondFactorGrant != null) {
        headers['X-Step-Up-Grant'] = validatedToken(
          await secondFactorGrant!(feature),
        );
        guard();
      }
      headers.addAll(await api.headers(target, readToken));
      guard();
      return Map.unmodifiable(headers);
    } catch (_) {
      _emit(SecurityEvent.denied);
      throw StateError('Authorization rejected.');
    }
  }

  /// Reports configured capabilities only. No runtime success is implied.
  Map<String, bool> get configuration => Map.unmodifiable({
    'screenPrivacy': profile.requireShield,
    'requireKnownDevice': profile.requireKnownDevice,
    'appCheck': appCheckToken != null,
    'secondFactor': secondFactorGrant != null,
    'releaseCurrent': decision('session') == ReleaseDecision.allowed,
  });

  /// Close the controller. The native shield remains enabled until explicitly
  /// disabled by the host after sensitive content has been removed.
  void dispose() {
    if (_closed) return;
    _closed = true;
    _expiry?.cancel();
    session.dispose();
    _events.close();
  }
}
