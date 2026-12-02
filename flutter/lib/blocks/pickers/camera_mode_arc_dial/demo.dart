import 'package:flutter/widgets.dart';

import 'camera_mode_arc_dial.dart';

/// Swift's ComponentStage: black, with the dial centred on a 360 pt stage.
class CameraModeArcDialDemo extends StatelessWidget {
  const CameraModeArcDialDemo({super.key});

  static const double loop = CameraModeArcDial.loop;

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF000000),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 360,
          width: double.infinity,
          child: Center(child: CameraModeArcDial()),
        ),
      ),
    ),
  );
}
