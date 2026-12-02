import 'package:flutter/widgets.dart';

import 'hold_to_speak_input.dart';

/// The field alone on dark grey, centred in a 300 pt box in the safe area (Swift's `ComponentStage`).
class HoldToSpeakInputDemo extends StatelessWidget {
  const HoldToSpeakInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF2B2B2B),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 300,
          width: double.infinity,
          child: Center(child: HoldToSpeakInput()),
        ),
      ),
    ),
  );
}
