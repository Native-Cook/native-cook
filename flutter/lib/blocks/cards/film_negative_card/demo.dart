import 'package:flutter/widgets.dart';

import 'film_negative_card.dart';

/// The strip and the light table fill the screen.
class FilmNegativeCardDemo extends StatelessWidget {
  const FilmNegativeCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const FilmNegativeCard(autoPlay: true);
}
