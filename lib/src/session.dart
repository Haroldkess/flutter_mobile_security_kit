import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';

/// Prompts for enrolled biometrics only. A device PIN is not a fallback.
Future<bool> verifyBiometrics({required String reason}) => LocalAuthentication()
    .authenticate(localizedReason: reason, biometricOnly: true);

/// A controller starts locked. Own it above the protected navigation subtree.
class SessionLock extends ChangeNotifier with WidgetsBindingObserver {
  SessionLock({
    required this.verify,
    this.idleTimeout,
    this.onLock,
    this.lifetime = const Duration(minutes: 5),
  }) {
    if (idleTimeout != null && idleTimeout! <= Duration.zero) {
      throw ArgumentError.value(idleTimeout, "idleTimeout");
    }
    if (lifetime <= Duration.zero) {
      throw ArgumentError.value(lifetime, 'lifetime');
    }
    final binding = WidgetsBinding.instance;
    _active = binding.lifecycleState == AppLifecycleState.resumed;
    binding.addObserver(this);
  }

  /// Return true only after a successful local identity check.
  final Future<bool> Function() verify;

  /// Fixed maximum time from success. Touches never extend this interval.
  final Duration lifetime;

  /// Optional inactivity limit, independent of the fixed lifetime.
  final Duration? idleTimeout;

  /// Called when lock invalidates a session or an in-flight prompt.
  final VoidCallback? onLock;
  Timer? _idle;
  final _idleClock = Stopwatch();

  /// Changes on lock, disposal and each successful unlock.
  int get generation => _epoch;

  /// Refresh the idle limit after user input, never the absolute lifetime.
  void interaction() {
    if (!unlocked || idleTimeout == null) return;
    _idleClock
      ..reset()
      ..start();
    _idle?.cancel();
    _idle = Timer(idleTimeout!, lock);
  }

  final _clock = Stopwatch();
  Timer? _expiry;
  int _epoch = 0;
  bool _pending = false, _closed = false, _active = false;

  /// Whether a verification callback is outstanding.
  bool get verifying => _pending;

  /// True only while the app is resumed.
  bool get active => _active && !_closed;

  /// Whether protected content can currently be shown.
  bool get unlocked =>
      active &&
      _clock.isRunning &&
      _clock.elapsed < lifetime &&
      (idleTimeout == null || _idleClock.elapsed < idleTimeout!);

  /// Returns false on cancellation, failure, overlapping prompts or stale results.
  Future<bool> unlock() async {
    if (!active || _pending || unlocked) return false;
    final attempt = _epoch;
    _pending = true;
    try {
      notifyListeners();
      if (_closed || attempt != _epoch || !_active) return false;
      if (!await verify() || !active || attempt != _epoch) return false;
      _epoch++;
      _idleClock.reset();
      _clock
        ..reset()
        ..start();
      _expiry?.cancel();
      _expiry = Timer(lifetime, lock);
      interaction();
      return true;
    } on Exception {
      return false;
    } finally {
      _pending = false;
      if (!_closed) notifyListeners();
    }
  }

  void _invalidate() {
    _epoch++;
    _expiry?.cancel();
    _clock.stop();
    _idle?.cancel();
    _idleClock.stop();
  }

  /// Invalidates even an in-flight prompt. Its result cannot reopen this session.
  void lock() {
    if (_closed) return;
    _invalidate();
    onLock?.call();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    _active = state == AppLifecycleState.resumed;
    // Native biometric sheets can cause a brief inactive transition.
    if (state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive) {
      final notify = _clock.isRunning || _pending;
      _invalidate();
      if (notify) onLock?.call();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _closed = true;
    _invalidate();
    super.dispose();
  }
}

/// Builds only one branch. The protected subtree is removed while inactive.
class SessionGate extends StatelessWidget {
  /// Rebuilds when the session changes.
  const SessionGate({
    super.key,
    required this.session,
    required this.locked,
    required this.content,
  });

  /// Owner of the local session.
  final SessionLock session;

  /// Builds the non-sensitive fallback.
  final WidgetBuilder locked;

  /// Builds sensitive content only while unlocked.
  final WidgetBuilder content;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final allowed = session.unlocked;
      return Listener(
        onPointerDown: (_) => session.interaction(),
        child: KeyedSubtree(
          key: ValueKey(allowed),
          child: Builder(builder: allowed ? content : locked),
        ),
      );
    },
  );
}
