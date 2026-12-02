import 'package:flutter/widgets.dart';

import 'orbit_prompt_pill.dart';

/// The pill alone on light grey, centred in a 380 pt box (Swift's `ComponentStage`).
class OrbitPromptPillDemo extends StatelessWidget {
  const OrbitPromptPillDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF4F4F4),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 380,
          width: double.infinity,
          child: Center(child: OrbitPromptPill(autoPlay: true)),
        ),
      ),
    ),
  );
}
