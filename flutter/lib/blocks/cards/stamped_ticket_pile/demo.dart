import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'stamped_ticket_pile.dart';

/// The pile on the Swift demo's stage: a pale backdrop and a 560 pt box in the middle.
class StampedTicketPileDemo extends StatelessWidget {
  const StampedTicketPileDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: rgb(0xf7f1f1),
    child: const Center(
      child: SizedBox(
        height: 560,
        width: double.infinity,
        child: StampedTicketPile(),
      ),
    ),
  );
}
