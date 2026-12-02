import 'package:flutter/widgets.dart';

import 'cashback_pick_five.dart';

/// The rewards screen full screen, under the status bar as in the Swift demo.
class CashbackPickFiveDemo extends StatelessWidget {
  const CashbackPickFiveDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFEFF2FB), child: CashbackPickFive());
}
