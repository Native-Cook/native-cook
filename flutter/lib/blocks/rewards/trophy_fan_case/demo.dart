import 'package:flutter/widgets.dart';

import 'trophy_fan_case.dart';

/// The trophy case full screen, under the status bar and the home indicator.
class TrophyFanCaseDemo extends StatelessWidget {
  const TrophyFanCaseDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF000000),
    child: TrophyFanCase(autoPlay: true),
  );
}
