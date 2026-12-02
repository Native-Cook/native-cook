import 'package:flutter/widgets.dart';

import 'mood_card_shuffle.dart';

/// The place finder on the whole screen, swiping and reshuffling by itself: two cards, a
/// reshuffle to Nature, a card, a reshuffle to Wild, two cards and back to Quiet every 14 s.
/// A touch pauses the film for 4 s, as in Swift.
class MoodCardShuffleDemo extends StatelessWidget {
  const MoodCardShuffleDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF2A2820),
    child: MoodCardShuffle(autoPlay: true),
  );
}
