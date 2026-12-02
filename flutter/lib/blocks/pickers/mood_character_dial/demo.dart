import 'package:flutter/widgets.dart';

import 'mood_character_dial.dart';

/// The dial on its near-black stage, in a 660 pt box centred in the safe area (Swift's `ComponentStage`).
class MoodCharacterDialDemo extends StatelessWidget {
  const MoodCharacterDialDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF141b1c),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 660,
          width: double.infinity,
          child: MoodCharacterDial(),
        ),
      ),
    ),
  );
}
