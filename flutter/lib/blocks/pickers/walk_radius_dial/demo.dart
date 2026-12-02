import 'package:flutter/widgets.dart';

import 'walk_radius_dial.dart';

/// Swift's ComponentStage: a white page with the dial centred on a 540 pt stage.
class WalkRadiusDialDemo extends StatelessWidget {
  const WalkRadiusDialDemo({super.key});

  static const double loop = WalkRadiusDial.loop;

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFFFFFFF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 540,
          width: double.infinity,
          child: Center(child: WalkRadiusDial()),
        ),
      ),
    ),
  );
}
