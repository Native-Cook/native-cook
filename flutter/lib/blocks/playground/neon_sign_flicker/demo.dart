import 'package:flutter/widgets.dart';

import 'neon_sign_flicker.dart';

/// The sign alone on its wall, powering on, browning out, swinging and powering down by itself.
class NeonSignFlickerDemo extends StatelessWidget {
  const NeonSignFlickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const NeonSignFlicker(autoPlay: true);
}
