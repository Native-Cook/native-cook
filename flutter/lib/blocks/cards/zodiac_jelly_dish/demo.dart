import 'package:flutter/widgets.dart';

import 'zodiac_jelly_dish.dart';

/// The dish card full screen, playing its loop.
class ZodiacJellyDishDemo extends StatelessWidget {
  const ZodiacJellyDishDemo({super.key});

  @override
  Widget build(BuildContext context) => const ZodiacJellyDish(autoPlay: true);
}
