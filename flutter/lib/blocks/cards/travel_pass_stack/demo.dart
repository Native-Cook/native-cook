import 'package:flutter/widgets.dart';

import 'travel_pass_stack.dart';

/// The panel on its night blue stage, centred in a 660 pt box in the safe area (Swift's `ComponentStage`).
class TravelPassStackDemo extends StatelessWidget {
  const TravelPassStackDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF1D1E30),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 660,
          width: double.infinity,
          child: Center(child: TravelPassStack()),
        ),
      ),
    ),
  );
}
