import 'package:flutter/widgets.dart';

import 'wave_field_pad.dart';

/// Swift's demo: the pad full screen, playing by itself.
class WaveFieldPadDemo extends StatelessWidget {
  const WaveFieldPadDemo({super.key});

  static const double loop = WaveFieldPad.loop;

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF151216), child: WaveFieldPad());
}
