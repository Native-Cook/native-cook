import 'package:flutter/widgets.dart';

import 'poster_morph_carousel.dart';

/// The poster wall on the whole screen, changing posters by itself.
class PosterMorphCarouselDemo extends StatelessWidget {
  const PosterMorphCarouselDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const PosterMorphCarousel(autoPlay: true);
}
