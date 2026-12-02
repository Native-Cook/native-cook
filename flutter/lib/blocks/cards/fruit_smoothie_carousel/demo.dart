import 'package:flutter/widgets.dart';

import 'fruit_smoothie_carousel.dart';

class FruitSmoothieCarouselDemo extends StatelessWidget {
  const FruitSmoothieCarouselDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const FruitSmoothieCarousel(autoPlay: true);
}
