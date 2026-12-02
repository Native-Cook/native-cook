import 'package:flutter/widgets.dart';

import 'tape_measure_picker.dart';

/// The height step of the onboarding, playing its 8 s loop.
class TapeMeasurePickerDemo extends StatelessWidget {
  const TapeMeasurePickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const TapeMeasurePicker(autoPlay: true);
}
