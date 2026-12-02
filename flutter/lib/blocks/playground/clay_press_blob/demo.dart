import 'package:flutter/widgets.dart';

import 'clay_press_blob.dart';

/// Swift's demo: the clay alone on its studio sweep, being poked, pulled, thrown and squeezed by
/// itself.
class ClayPressBlobDemo extends StatelessWidget {
  const ClayPressBlobDemo({super.key});

  static const double loop = ClayPressBlob.loop;

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFF2EEE8), child: ClayPressBlob());
}
