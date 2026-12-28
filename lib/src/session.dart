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
    this.lifetime = const Duration(minutes: 5),
  }) {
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
  final _clock = Stopwatch();
  Timer? _expiry;
  int _epoch = 0;
  bool _pending = false, _closed = false, _active = false;

  bool get verifying => _pending;
  bool get active => _active && !_closed;
  bool get unlocked => active && _clock.isRunning && _clock.elapsed < lifetime;

  /// Returns false on cancellation, failure, overlapping prompts or stale results.
  Future<bool> unlock() async {
    if (!active || _pending || unlocked) return false;
    final attempt = _epoch;
    _pending = true;
    try {
      notifyListeners();
      if (_closed || attempt != _epoch || !_active) return false;
      if (!await verify() || !active || attempt != _epoch) return false;
      _clock
        ..reset()
        ..start();
      _expiry?.cancel();
      _expiry = Timer(lifetime, lock);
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
  }

  /// Invalidates even an in-flight prompt. Its result cannot reopen this session.
  void lock() {
    if (_closed) return;
    _invalidate();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_closed) return;
    _active = state == AppLifecycleState.resumed;
    // Native biometric sheets can cause a brief inactive transition.
    if (state != AppLifecycleState.resumed &&
        state != AppLifecycleState.inactive) {
      _invalidate();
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
  const SessionGate({
    super.key,
    required this.session,
    required this.locked,
    required this.content,
  });
  final SessionLock session;
  final WidgetBuilder locked;
  final WidgetBuilder content;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final allowed = session.unlocked;
      return KeyedSubtree(
        key: ValueKey(allowed),
        child: allowed ? content(context) : locked(context),
      );
    },
  );
}
