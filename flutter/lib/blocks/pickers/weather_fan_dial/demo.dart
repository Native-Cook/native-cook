import 'package:flutter/widgets.dart';

import 'weather_fan_dial.dart';

/// Swift's ComponentStage: a slate page with the dial centred on a 360 pt stage.
class WeatherFanDialDemo extends StatelessWidget {
  const WeatherFanDialDemo({super.key});

  static const double loop = WeatherFanDial.loop;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF2C2D32),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 360,
          width: double.infinity,
          child: Center(child: WeatherFanDial()),
        ),
      ),
    ),
  );
}
