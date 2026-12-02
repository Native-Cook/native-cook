import 'package:flutter/widgets.dart';

import 'pendulum_wave.dart';

/// The pendulums alone on the whole screen, released and toured by themselves.
class PendulumWaveDemo extends StatelessWidget {
  const PendulumWaveDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF0D0E10), child: PendulumWave());
}
