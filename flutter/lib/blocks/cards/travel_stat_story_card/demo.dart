import 'package:flutter/widgets.dart';

import 'travel_stat_story_card.dart';

/// The card on its warm grey stage, centred in a 560 pt box in the safe area (Swift's `ComponentStage`).
class TravelStatStoryCardDemo extends StatelessWidget {
  const TravelStatStoryCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE9E8E4),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 560,
          width: double.infinity,
          child: Center(child: TravelStatStoryCard()),
        ),
      ),
    ),
  );
}
