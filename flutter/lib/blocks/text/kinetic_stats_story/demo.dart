import 'package:flutter/widgets.dart';

import 'kinetic_stats_story.dart';

/// The story full bleed, playing by itself, as Swift's demo shows it.
class KineticStatsStoryDemo extends StatelessWidget {
  const KineticStatsStoryDemo({super.key});

  @override
  Widget build(BuildContext context) => const KineticStatsStory(autoPlay: true);
}
