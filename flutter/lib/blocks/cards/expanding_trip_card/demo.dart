import 'package:flutter/widgets.dart';

import 'expanding_trip_card.dart';

/// The panel on its pale grey stage, in a 680 pt box centred in the safe area (Swift's `ComponentStage`).
class ExpandingTripCardDemo extends StatelessWidget {
  const ExpandingTripCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE9EAEC),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 680,
          width: double.infinity,
          child: ExpandingTripCard(),
        ),
      ),
    ),
  );
}
