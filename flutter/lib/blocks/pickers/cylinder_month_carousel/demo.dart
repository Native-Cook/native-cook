import 'package:flutter/widgets.dart';

import 'cylinder_month_carousel.dart';

/// The carousel on its charcoal stage, in a 540 pt box centred in the safe area (Swift's `ComponentStage`).
class CylinderMonthCarouselDemo extends StatelessWidget {
  const CylinderMonthCarouselDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF1B1B1D),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 540,
          width: double.infinity,
          child: Center(child: CylinderMonthCarousel()),
        ),
      ),
    ),
  );
}
