import 'package:flutter/widgets.dart';

import 'trail_route_card.dart';

/// The card on its pale grey stage, centred in a 480 pt box in the safe area (Swift's `ComponentStage`).
class TrailRouteCardDemo extends StatelessWidget {
  const TrailRouteCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF0F0F0),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 480,
          width: double.infinity,
          child: Center(child: TrailRouteCard()),
        ),
      ),
    ),
  );
}
