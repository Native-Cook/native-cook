import 'package:flutter/widgets.dart';

import 'resort_weather_card.dart';

/// The panel on its near-black stage, in a 660 pt box centred in the safe area (Swift's `ComponentStage`).
class ResortWeatherCardDemo extends StatelessWidget {
  const ResortWeatherCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF060709),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 660,
          width: double.infinity,
          child: ResortWeatherCard(),
        ),
      ),
    ),
  );
}
