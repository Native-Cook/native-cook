import 'package:flutter/widgets.dart';

import 'budget_scrub_scale.dart';

/// Swift's ComponentStage: a light grey page with the panel centred on a 520 pt stage.
class BudgetScrubScaleDemo extends StatelessWidget {
  const BudgetScrubScaleDemo({super.key});

  static const double loop = BudgetScrubScale.loop;

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE6E6EC),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: Center(child: BudgetScrubScale()),
        ),
      ),
    ),
  );
}
