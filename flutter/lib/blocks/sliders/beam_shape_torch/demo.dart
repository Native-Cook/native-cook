import 'package:flutter/widgets.dart';

import 'beam_shape_torch.dart';

/// The block full screen, as in Swift's demo (it lays itself out under the status bar).
class BeamShapeTorchDemo extends StatelessWidget {
  const BeamShapeTorchDemo({super.key});

  static const double loop = BeamShapeTorch.loop;

  @override
  Widget build(BuildContext context) => const BeamShapeTorch();
}
