import 'package:flutter/widgets.dart';

import 'split_flap_board.dart';

/// The board fills the screen, as Swift's demo shows it.
class SplitFlapBoardDemo extends StatelessWidget {
  const SplitFlapBoardDemo({super.key});

  @override
  Widget build(BuildContext context) => const SplitFlapBoard(autoPlay: true);
}
