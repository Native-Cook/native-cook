import 'package:flutter/widgets.dart';

import 'model_picker_prompt.dart';

/// The prompt box on a near-black stage, centred in a 520 pt box in the safe area (Swift's
/// `ComponentStage`); the stage stays put when the keyboard comes up.
class ModelPickerPromptDemo extends StatelessWidget {
  const ModelPickerPromptDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF0E0D0C),
    child: MediaQuery.removeViewInsets(
      context: context,
      removeBottom: true,
      child: const SafeArea(
        child: Center(
          child: SizedBox(
            height: 520,
            width: double.infinity,
            child: Center(child: ModelPickerPrompt(autoPlay: true)),
          ),
        ),
      ),
    ),
  );
}
