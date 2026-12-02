import 'package:flutter/widgets.dart';

import 'folding_message_bar.dart';

/// The bar alone on near-black, centred in a 390 pt box (Swift's `ComponentStage`).
class FoldingMessageBarDemo extends StatelessWidget {
  const FoldingMessageBarDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF00080A),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 390,
          width: double.infinity,
          child: Center(child: FoldingMessageBar(autoPlay: true)),
        ),
      ),
    ),
  );
}
