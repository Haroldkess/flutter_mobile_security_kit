import 'package:flutter/foundation.dart';
// Keep the Flutter 3.38-compatible Material entry point for older SDKs.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_mobile_security_kit/flutter_mobile_security_kit.dart';

void main() => runApp(const Demo());

class Demo extends StatefulWidget {
  const Demo({super.key});
  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  static const simulation = kIsWeb || bool.fromEnvironment('SIMULATE');
  late final SessionLock session;
  String? error;
  @override
  void initState() {
    super.initState();
    session = SessionLock(
      lifetime: const Duration(seconds: 15),
      verify: () => simulation
          ? Future.value(true)
          : verifyBiometrics(reason: 'Unlock your sample workspace'),
    );
  }

  @override
  void dispose() {
    session.dispose();
    super.dispose();
  }

  Future<void> open() async {
    final ok = await session.unlock();
    if (mounted) {
      setState(
        () => error = ok
            ? null
            : 'Unlock failed or cancelled. Check biometric enrollment and try again.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Session lock',
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xffa38bff),
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff0e0d17),
    ),
    home: Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SessionGate(
                session: session,
                locked: (_) => panel(false),
                content: (_) => panel(true),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget panel(bool unlocked) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Text(
        'FLUTTER  /  MOBILE SECURITY KIT',
        style: TextStyle(
          letterSpacing: 2,
          fontSize: 12,
          color: Color(0xffc6b4ff),
        ),
      ),
      const SizedBox(height: 36),
      Icon(
        unlocked ? Icons.lock_open_rounded : Icons.fingerprint,
        size: 84,
        color: unlocked ? const Color(0xff64ebc6) : const Color(0xffbda7ff),
      ),
      const SizedBox(height: 24),
      Text(
        unlocked ? 'Session open' : 'Session locked',
        style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 14),
      Text(
        unlocked
            ? 'Sample invoice  •  INV-024\nThe session locks after 15 seconds or when you leave the app.'
            : simulation
            ? 'Simulation only. No biometric check or real data.'
            : 'Use enrolled biometrics to view a sample invoice.',
        textAlign: TextAlign.center,
        style: const TextStyle(height: 1.6, color: Color(0xffcbc6d7)),
      ),
      if (!unlocked && error != null) Text(error!, textAlign: TextAlign.center),
      const SizedBox(height: 28),
      FilledButton(
        onPressed: !session.active || session.verifying
            ? null
            : unlocked
            ? session.lock
            : open,
        child: Text(
          unlocked
              ? 'Lock now'
              : simulation
              ? 'Simulate unlock'
              : 'Unlock with biometrics',
        ),
      ),
    ],
  );
}
