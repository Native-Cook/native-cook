import 'package:flutter/widgets.dart';

import 'bending_line_humidity_slider.dart';

/// Swift's ComponentStage: the night background and the slider centred on a 640 pt stage.
class BendingLineHumiditySliderDemo extends StatelessWidget {
  const BendingLineHumiditySliderDemo({super.key});

  static const double loop = BendingLineHumiditySlider.loop;

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF070A26),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 640,
          width: double.infinity,
          child: Center(child: BendingLineHumiditySlider()),
        ),
      ),
    ),
  );
}
