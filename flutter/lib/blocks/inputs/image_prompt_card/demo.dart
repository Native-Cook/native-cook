import 'package:flutter/widgets.dart';

import 'image_prompt_card.dart';

/// The card on light grey, centred in a 460 pt box in the safe area (Swift's `ComponentStage`);
/// the stage stays put when the keyboard comes up.
class ImagePromptCardDemo extends StatelessWidget {
  const ImagePromptCardDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF3F3F5),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: const SafeArea(
        child: Center(
          child: SizedBox(
            height: 460,
            width: double.infinity,
            child: Center(child: ImagePromptCard(autoPlay: true)),
          ),
        ),
      ),
    ),
  );
}
