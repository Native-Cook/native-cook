import 'package:flutter/widgets.dart';

import 'violet_rocker_card.dart';

/// The rocker full screen, playing its loop.
class VioletRockerCardDemo extends StatelessWidget {
  const VioletRockerCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const VioletRockerCard(autoPlay: true);
}
