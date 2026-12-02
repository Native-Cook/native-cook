import 'package:flutter/widgets.dart';

import 'wind_chime_tones.dart';

/// Swift's demo: the speaker page full screen, playing by itself.
class WindChimeTonesDemo extends StatelessWidget {
  const WindChimeTonesDemo({super.key});

  static const double loop = WindChimeTones.loop;

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF2A2A2B), child: WindChimeTones());
}
