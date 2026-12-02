import 'package:flutter/widgets.dart';

import 'route_progress_card.dart';

/// The planner on its light grey stage, in a 400 pt box centred in the safe area (Swift's `ComponentStage`).
class RouteProgressCardDemo extends StatelessWidget {
  const RouteProgressCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE8E8EA),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 400,
          width: double.infinity,
          child: RouteProgressCard(),
        ),
      ),
    ),
  );
}
