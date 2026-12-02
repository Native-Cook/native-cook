import 'package:flutter/widgets.dart';

import 'sky_time_scrub.dart';

/// The sky full screen, edge to edge (Swift's demo ignores the safe area).
class SkyTimeScrubDemo extends StatelessWidget {
  const SkyTimeScrubDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF020203), child: SkyTimeScrub());
}
