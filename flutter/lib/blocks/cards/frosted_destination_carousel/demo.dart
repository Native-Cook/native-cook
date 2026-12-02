import 'package:flutter/widgets.dart';

import 'frosted_destination_carousel.dart';

/// The carousel on its pale backdrop, in a 440 pt box centred in the safe area (Swift's
/// `ComponentStage`).
class FrostedDestinationCarouselDemo extends StatelessWidget {
  const FrostedDestinationCarouselDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE6EAF0),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: FrostedDestinationCarousel(),
        ),
      ),
    ),
  );
}
