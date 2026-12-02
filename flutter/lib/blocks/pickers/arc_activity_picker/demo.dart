import 'package:flutter/widgets.dart';

import 'arc_activity_picker.dart';

/// The wheel on its pale grey stage, in a 700 pt box centred in the safe area (Swift's `ComponentStage`).
class ArcActivityPickerDemo extends StatelessWidget {
  const ArcActivityPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF3F3F3),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 700,
          width: double.infinity,
          child: ArcActivityPicker(),
        ),
      ),
    ),
  );
}
