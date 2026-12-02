import 'package:flutter/widgets.dart';

import 'morph_bubble_column.dart';

/// The survey column full screen (status bar hidden in Swift), walking its selection, opening a site and
/// closing it by itself.
class MorphBubbleColumnDemo extends StatelessWidget {
  const MorphBubbleColumnDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF4F4F0),
    child: SizedBox.expand(child: MorphBubbleColumn()),
  );
}
