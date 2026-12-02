import 'package:flutter/widgets.dart';

import 'segmented_ring_selector.dart';

/// The ring on its dark teal stage, centred in the safe area (Swift's `ComponentStage`).
class SegmentedRingSelectorDemo extends StatelessWidget {
  const SegmentedRingSelectorDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF22343A),
    child: SafeArea(child: Center(child: SegmentedRingSelector())),
  );
}
