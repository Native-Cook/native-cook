import 'package:flutter/widgets.dart';

import 'pull_cord_light.dart';

/// Swift's demo: the lamp alone on the screen, switching itself on and off.
class PullCordLightDemo extends StatelessWidget {
  const PullCordLightDemo({super.key});

  static const double loop = PullCordLight.loop;

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF05060A), child: PullCordLight());
}
