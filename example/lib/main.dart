import 'dart:async';
import 'package:flutter/foundation.dart';
// Keep compatibility with SDKs before the Material package split.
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
  static const purple = Color(0xffc4aeff), mint = Color(0xff73ebcc);
  late final SecurityKit kit;
  int revision = 0;
  bool maintenance = false, update = false, pause = false;
  String result = '';
  final history = <String>[];
  late final StreamSubscription<SecurityEvent> sub;

  ReleasePolicy policy() => ReleasePolicy(
    revision: ++revision,
    minimumBuild: update ? 11 : 10,
    maintenance: maintenance,
    disabled: pause ? {'invoice'} : {},
    expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
  );

  @override
  void initState() {
    super.initState();
    kit = SecurityKit(
      profile: const SecurityProfile(
        lifetime: Duration(seconds: 45),
        idle: Duration(seconds: 15),
      ),
      build: 10,
      policy: policy(),
      api: BearerPolicy(Uri.parse('https://api.example.invalid')),
      verify: () => simulation
          ? Future.value(true)
          : verifyBiometrics(reason: 'View a sample invoice'),
      shield: simulation ? (_) async {} : DeviceProtection.shield,
      inspect: simulation
          ? () async => DeviceRisk.unknown
          : DeviceProtection.inspect,
      readToken: () async => 'synthetic',
    );
    sub = kit.events.listen((event) {
      if (!mounted) return;
      setState(() {
        history.insert(0, event.name);
        if (history.length > 3) history.removeLast();
        if (event == SecurityEvent.locked) result = '';
      });
    });
  }

  @override
  void dispose() {
    sub.cancel();
    kit.dispose();
    super.dispose();
  }

  void change(VoidCallback edit) {
    setState(() {
      edit();
      result = '';
      kit.update(policy());
    });
  }

  Future<void> open() async {
    final ok = await kit.unlock();
    if (mounted) {
      setState(
        () => result = ok
            ? ''
            : 'Access denied. Check your biometric enrollment and device status.',
      );
    }
  }

  Future<void> check() async {
    var message = 'Invoice request permitted locally. No data sent.';
    try {
      await kit.authorize(
        kit.api.origin.resolve('/invoices'),
        feature: 'invoice',
      );
    } on StateError {
      message = 'Invoice requests are blocked.';
    }
    if (mounted && kit.session.unlocked) setState(() => result = message);
  }

  Widget panel(BuildContext context, bool unlocked) {
    final state = kit.decision('session');
    final blocked = state != ReleaseDecision.allowed;
    final title = switch (state) {
      ReleaseDecision.maintenance => 'Maintenance',
      ReleaseDecision.updateRequired => 'Update required',
      ReleaseDecision.expired => 'Policy expired',
      _ => unlocked ? 'Session open' : 'Session locked',
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xff292141), Color(0xff171622)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: const Color(0xff42395f)),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Icon(
            blocked
                ? Icons.shield_outlined
                : unlocked
                ? Icons.lock_open_rounded
                : Icons.fingerprint,
            size: 54,
            color: unlocked ? mint : purple,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 27, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            blocked
                ? 'Build 10 is blocked by policy. Reset the controls below.'
                : unlocked
                ? 'Sample invoice · INV-024\n15s idle limit · 45s maximum'
                : 'The invoice is hidden until you unlock.',
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.5, color: Color(0xffccc6dd)),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (!blocked)
                FilledButton(
                  onPressed: !kit.session.active || kit.session.verifying
                      ? null
                      : unlocked
                      ? kit.session.lock
                      : open,
                  child: Text(
                    unlocked
                        ? 'Lock now'
                        : simulation
                        ? 'Simulate unlock'
                        : 'Use biometrics',
                  ),
                ),
              if (unlocked)
                OutlinedButton(
                  onPressed: check,
                  child: const Text('Check request'),
                ),
            ],
          ),
          if (result.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(result, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mobile Security Kit',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: purple,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff0e0d17),
    ),
    home: Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 490),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'MOBILE SECURITY KIT',
                    style: TextStyle(
                      color: purple,
                      fontSize: 13,
                      letterSpacing: 2,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    simulation
                        ? 'Simulation only · No real biometric or device checks'
                        : 'Local device checks · Sample data only',
                    style: const TextStyle(color: Color(0xffc4bfce)),
                  ),
                  const SizedBox(height: 18),
                  SessionGate(
                    session: kit.session,
                    locked: (c) => panel(c, false),
                    content: (c) => panel(c, true),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    'Release controls   /   v$revision',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Each policy change locks the session.',
                    style: TextStyle(color: Color(0xffb5aec7)),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Maintenance mode'),
                    value: maintenance,
                    onChanged: (v) => change(() => maintenance = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Require build 11'),
                    value: update,
                    onChanged: (v) => change(() => update = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pause invoice requests'),
                    value: pause,
                    onChanged: (v) => change(() => pause = v),
                  ),
                  const Divider(),
                  Text(
                    history.isEmpty
                        ? 'No session events yet'
                        : history.join('   /   '),
                    style: const TextStyle(color: mint),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
