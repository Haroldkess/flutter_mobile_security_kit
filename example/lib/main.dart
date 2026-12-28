import 'dart:async';
import 'dart:math' as math;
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
  final history = <(SecurityEvent, DateTime)>[];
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
        history.insert(0, (event, DateTime.now()));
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
    final accent = blocked
        ? amber
        : unlocked
        ? mint
        : purple;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        gradient: RadialGradient(
          center: const Alignment(0, -.52),
          radius: .94,
          colors: [
            accent.withValues(alpha: .23),
            const Color(0xff161521),
            surface,
          ],
        ),
        border: Border.all(color: accent.withValues(alpha: .24)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 26),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TweenAnimationBuilder<double>(
              key: ValueKey(title),
              duration: Duration(
                milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 620,
              ),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: 0, end: 1),
              builder: (_, v, child) => CustomPaint(
                painter: _Signal(accent, v),
                child: SizedBox(
                  width: double.infinity,
                  height: 174,
                  child: Center(child: child),
                ),
              ),
              child: Icon(
                blocked
                    ? Icons.shield_outlined
                    : unlocked
                    ? Icons.lock_open_rounded
                    : Icons.fingerprint_rounded,
                size: 68,
                color: accent,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                children: [
                  Semantics(
                    liveRegion: true,
                    header: true,
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 32,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    switch (state) {
                      ReleaseDecision.maintenance =>
                        'Turn off maintenance mode to restore access.',
                      ReleaseDecision.updateRequired =>
                        'This demo runs build 10. Turn off the build 11 requirement to continue.',
                      ReleaseDecision.expired =>
                        'Restart the demo to refresh the policy.',
                      _ =>
                        unlocked
                            ? 'Sample invoice · INV-024'
                            : 'Unlock to view the sample invoice.',
                    },
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      color: soft,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      if (!blocked)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: accent,
                            foregroundColor: const Color(0xff171126),
                          ),
                          onPressed:
                              !kit.session.active || kit.session.verifying
                              ? null
                              : unlocked
                              ? kit.session.lock
                              : open,
                          icon: Icon(
                            unlocked
                                ? Icons.lock_outline
                                : Icons.lock_open_rounded,
                            size: 19,
                          ),
                          label: Text(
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
                      if (blocked && state != ReleaseDecision.expired)
                        OutlinedButton.icon(
                          onPressed: () => change(() {
                            maintenance = false;
                            update = false;
                            pause = false;
                          }),
                          icon: const Icon(Icons.restart_alt),
                          label: const Text('Reset controls'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '15s idle timeout   ·   45s session limit',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: muted),
                  ),
                  if (result.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          result,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: result.contains('permitted') ? mint : amber,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static const surface = Color(0xff14141e),
      edge = Color(0xff2c2b3b),
      soft = Color(0xffd3cfe4),
      muted = Color(0xffafaac2),
      amber = Color(0xffffc481);
  static const heading = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w600,
    letterSpacing: -.45,
  );
  BoxDecoration get box => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(26),
    border: Border.all(color: edge),
  );

  Widget toggle(
    IconData icon,
    String label,
    String detail,
    bool value,
    ValueChanged<bool> updateValue,
  ) {
    return Builder(
      builder: (context) {
        final compact =
            MediaQuery.sizeOf(context).width < 395 ||
            MediaQuery.textScalerOf(context).scale(16) > 21;
        return MergeSemantics(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => updateValue(!value),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Row(
                children: [
                  if (!compact) ...[
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: (value ? amber : purple).withValues(alpha: .1),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: Icon(
                        icon,
                        size: 21,
                        color: value ? amber : purple,
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          detail,
                          style: const TextStyle(
                            color: muted,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Switch(
                    value: value,
                    onChanged: updateValue,
                    activeTrackColor: purple,
                    inactiveThumbColor: soft,
                    inactiveTrackColor: edge,
                    trackOutlineColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget controls() => Container(
    decoration: box,
    padding: const EdgeInsets.fromLTRB(22, 24, 22, 14),
    child: Material(
      type: MaterialType.transparency,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          Row(
            children: [
              const Expanded(child: Text('Release controls', style: heading)),
              Text(
                'v$revision',
                style: const TextStyle(
                  color: purple,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Changing a policy locks the session.',
            style: TextStyle(color: muted, height: 1.4),
          ),
          const SizedBox(height: 12),
          toggle(
            Icons.build_outlined,
            'Maintenance mode',
            'Suspend access for everyone.',
            maintenance,
            (v) => change(() => maintenance = v),
          ),
          const Divider(height: 1, color: edge),
          toggle(
            Icons.system_update_rounded,
            'Require build 11',
            'Block the current build (10).',
            update,
            (v) => change(() => update = v),
          ),
          const Divider(height: 1, color: edge),
          toggle(
            Icons.receipt_long_outlined,
            'Pause invoice requests',
            'Keep unlock available but deny requests.',
            pause,
            (v) => change(() => pause = v),
          ),
        ],
      ),
    ),
  );

  Widget activity() => Container(
    width: double.infinity,
    decoration: box,
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.monitor_heart_outlined, color: purple),
            SizedBox(width: 10),
            Expanded(child: Text('Session activity', style: heading)),
          ],
        ),
        const SizedBox(height: 12),
        if (history.isEmpty)
          const Text(
            'Unlock or change a policy to see events here.',
            style: TextStyle(color: muted, fontSize: 15),
          ),
        for (final (event, time) in history)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 8,
                  color: switch (event) {
                    SecurityEvent.opened => mint,
                    SecurityEvent.locked ||
                    SecurityEvent.policyChanged => purple,
                    _ => amber,
                  },
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(switch (event) {
                    SecurityEvent.opened => 'Session unlocked',
                    SecurityEvent.locked => 'Session locked',
                    SecurityEvent.policyChanged => 'Policy updated',
                    SecurityEvent.deviceBlocked => 'Device blocked',
                    SecurityEvent.denied => 'Access denied',
                    SecurityEvent.unavailable => 'Check unavailable',
                    SecurityEvent.verificationFailed => 'Verification failed',
                  }, style: const TextStyle(color: soft)),
                ),
                Text(
                  time.toIso8601String().substring(11, 19),
                  style: const TextStyle(
                    color: muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Mobile Security Kit',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: purple,
        brightness: Brightness.dark,
      ),
      scaffoldBackgroundColor: const Color(0xff0b0b12),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 50),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 50),
          foregroundColor: soft,
          side: const BorderSide(color: Color(0xff59536d)),
        ),
      ),
    ),
    home: Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 996),
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide =
                      c.maxWidth >= 840 &&
                      MediaQuery.textScalerOf(context).scale(16) < 21;
                  final gate = SessionGate(
                    session: kit.session,
                    locked: (c) => panel(c, false),
                    content: (c) => panel(c, true),
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 20,
                        runSpacing: 12,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.shield_moon_rounded,
                                color: purple,
                                size: 34,
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  'Mobile Security Kit',
                                  style: TextStyle(
                                    fontSize: wide ? 26 : 21,
                                    letterSpacing: -.7,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            simulation
                                ? 'Simulation only · No real biometric or device checks'
                                : 'Device checks · Sample data only',
                            style: const TextStyle(color: muted, height: 1.4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      if (wide)
                        IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(flex: 53, child: gate),
                              const SizedBox(width: 20),
                              Expanded(flex: 47, child: controls()),
                            ],
                          ),
                        )
                      else ...[
                        gate,
                        const SizedBox(height: 16),
                        controls(),
                      ],
                      const SizedBox(height: 18),
                      activity(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Signal extends CustomPainter {
  const _Signal(this.tint, this.phase);
  final Color tint;
  final double phase;
  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    canvas.translate(r, size.height / 2);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int i = 0; i < 27; i++) {
      final t = i / 26;
      final path = Path();
      for (double x = -r; x <= r; x += 2) {
        final u = x / r;
        final y =
            (38 * math.sin(5 * u + 3 * t + phase) + 32 * (t - .5)) *
            math.pow(1 - u.abs(), .55) *
            phase;
        if (x == -r) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      p.color = Color.lerp(
        tint,
        const Color(0xff80cfff),
        t,
      )!.withValues(alpha: .12 + .24 * t);
      canvas.drawPath(path, p);
    }
    p.style = PaintingStyle.fill;
    canvas.drawCircle(Offset.zero, 58, p..color = const Color(0xff171522));
    p.style = PaintingStyle.stroke;
    for (final radius in [58.0, 66.0, 79.0]) {
      canvas.drawCircle(
        Offset.zero,
        radius,
        p..color = tint.withValues(alpha: radius == 58 ? .67 : .21),
      );
    }
    p.strokeCap = StrokeCap.round;
    p.strokeWidth = 2;
    for (var i = 0; i < 2; i++) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 66),
        phase * 2 + i * math.pi,
        1.12,
        false,
        p..color = tint,
      );
    }
  }

  @override
  bool shouldRepaint(_Signal old) => old.tint != tint || old.phase != phase;
}
