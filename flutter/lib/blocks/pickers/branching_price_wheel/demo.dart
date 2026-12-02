import 'package:flutter/widgets.dart';

import 'branching_price_wheel.dart';

/// Swift's ComponentStage: a pale blue-grey page with the card centred on a 580 pt stage.
class BranchingPriceWheelDemo extends StatelessWidget {
  const BranchingPriceWheelDemo({super.key});

  static const double loop = BranchingPriceWheel.loop;

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFEEF3F7),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 580,
          width: double.infinity,
          child: Center(child: BranchingPriceWheel()),
        ),
      ),
    ),
  );
}
