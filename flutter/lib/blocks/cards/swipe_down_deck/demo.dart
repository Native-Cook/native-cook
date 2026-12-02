import 'package:flutter/widgets.dart';

import 'swipe_down_deck.dart';

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
class SwipeDownDeckDemo extends StatelessWidget {
  const SwipeDownDeckDemo({super.key});

  @override
  Widget build(BuildContext context) => const SwipeDownDeck(autoPlay: true);
}
