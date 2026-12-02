import 'package:flutter/widgets.dart';

import 'rising_tour_stack.dart';

/// The panel on its light grey stage, in a 680 pt box centred in the safe area (Swift's `ComponentStage`).
class RisingTourStackDemo extends StatelessWidget {
  const RisingTourStackDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFEBEBEB),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 680,
          width: double.infinity,
          child: RisingTourStack(),
        ),
      ),
    ),
  );
}
