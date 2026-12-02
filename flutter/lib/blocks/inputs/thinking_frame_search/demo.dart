import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'thinking_frame_search.dart';

/// The field on light grey, centred in a 340 pt box (Swift's `ComponentStage`).
class ThinkingFrameSearchDemo extends StatelessWidget {
  const ThinkingFrameSearchDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: ThinkingFrameSearchPalette.backdrop,
    child: const SafeArea(
      child: Center(
        child: SizedBox(
          height: 340,
          width: double.infinity,
          child: Center(child: ThinkingFrameSearch()),
        ),
      ),
    ),
  );
}
