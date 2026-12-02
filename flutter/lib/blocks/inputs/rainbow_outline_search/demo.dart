import 'package:flutter/widgets.dart';

import 'rainbow_outline_search.dart';

/// The search alone on light grey in a 240 pt box (Swift's `ComponentStage`), playing by itself.
class RainbowOutlineSearchDemo extends StatelessWidget {
  const RainbowOutlineSearchDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF3F3F3),
    child: Center(
      child: SizedBox(
        height: 240,
        width: double.infinity,
        child: Center(child: RainbowOutlineSearch()),
      ),
    ),
  );
}
