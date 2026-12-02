import 'package:flutter/widgets.dart';

import 'docking_prompt_card.dart';

/// The card on a near-black stage, centred in a 480 pt box in the safe area (Swift's
/// `ComponentStage`); the stage stays put when the keyboard comes up.
class DockingPromptCardDemo extends StatelessWidget {
  const DockingPromptCardDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF171717),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: const SafeArea(
        child: Center(
          child: SizedBox(
            height: 480,
            width: double.infinity,
            child: Center(child: DockingPromptCard(autoPlay: true)),
          ),
        ),
      ),
    ),
  );
}
