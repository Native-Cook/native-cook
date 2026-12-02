import 'package:flutter/widgets.dart';

import 'morphing_mic_pill.dart';

/// The panel alone on warm grey, centred in a 480 pt box (Swift's `ComponentStage`).
class MorphingMicPillDemo extends StatelessWidget {
  const MorphingMicPillDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE6E4DF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 480,
          width: double.infinity,
          child: Center(child: MorphingMicPill()),
        ),
      ),
    ),
  );
}
