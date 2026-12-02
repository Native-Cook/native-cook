import 'package:flutter/widgets.dart';

import 'domino_chain.dart';

/// Swift's demo: the table on the whole screen, laying, toppling and standing up its run by itself.
class DominoChainDemo extends StatelessWidget {
  const DominoChainDemo({super.key});

  static const double loop = DominoChain.loop;

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF07090A), child: DominoChain());
}
