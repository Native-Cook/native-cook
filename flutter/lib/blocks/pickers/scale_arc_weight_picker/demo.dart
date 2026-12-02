import 'package:flutter/widgets.dart';

import 'scale_arc_weight_picker.dart';

/// The card on its pale lilac stage, in a 440 pt box centred in the safe area (Swift's `ComponentStage`).
class ScaleArcWeightPickerDemo extends StatelessWidget {
  const ScaleArcWeightPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF4F3FA),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: Center(child: ScaleArcWeightPicker()),
        ),
      ),
    ),
  );
}
