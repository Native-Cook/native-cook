import 'package:flutter/widgets.dart';

import 'gooey_radial_picker.dart';

/// The picker on its pale stage, in a 440 pt box centred in the safe area (Swift's `ComponentStage`).
class GooeyRadialPickerDemo extends StatelessWidget {
  const GooeyRadialPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE9EEF2),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: GooeyRadialPicker(),
        ),
      ),
    ),
  );
}
