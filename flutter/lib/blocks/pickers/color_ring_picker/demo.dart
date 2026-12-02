import 'package:flutter/widgets.dart';

import 'color_ring_picker.dart';

/// The picker on its near-black stage, in a 460 pt box centred in the safe area (Swift's `ComponentStage`).
class ColorRingPickerDemo extends StatelessWidget {
  const ColorRingPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF121417),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 460,
          width: double.infinity,
          child: ColorRingPicker(),
        ),
      ),
    ),
  );
}
