import 'package:flutter/widgets.dart';

import 'sunburst_timer_dial.dart';

/// The dial on its warm white stage, in a 380 pt box centred in the safe area (Swift's `ComponentStage`).
class SunburstTimerDialDemo extends StatelessWidget {
  const SunburstTimerDialDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF5F4F1),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 380,
          width: double.infinity,
          child: SunburstTimerDial(autoPlay: true),
        ),
      ),
    ),
  );
}
