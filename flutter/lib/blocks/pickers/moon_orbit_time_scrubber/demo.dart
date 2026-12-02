import 'package:flutter/widgets.dart';

import 'moon_orbit_time_scrubber.dart';

/// The card on its night stage, in a 680 pt box centred in the safe area (Swift's `ComponentStage`).
class MoonOrbitTimeScrubberDemo extends StatelessWidget {
  const MoonOrbitTimeScrubberDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF05061A),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 680,
          width: double.infinity,
          child: MoonOrbitTimeScrubber(),
        ),
      ),
    ),
  );
}
