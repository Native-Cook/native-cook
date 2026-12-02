import 'package:flutter/widgets.dart';

import 'ferrofluid_blob.dart';
import 'motion.dart';

/// The dish alone on the whole screen, its magnets moving by themselves.
class FerrofluidBlobDemo extends StatelessWidget {
  const FerrofluidBlobDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: FfMetrics.background, child: const FerrofluidBlob());
}
