import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'truchet_wave_tiles.dart';

/// The tiles on the whole screen, sending waves, changing style and palette by themselves.
class TruchetWaveTilesDemo extends StatelessWidget {
  const TruchetWaveTilesDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: TwMetrics.background, child: TruchetWaveTiles());
}
