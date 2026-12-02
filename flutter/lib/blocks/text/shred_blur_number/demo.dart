import 'package:flutter/widgets.dart';

import 'shred_blur_number.dart';

/// The poster fills the screen, as Swift's demo shows it.
class ShredBlurNumberDemo extends StatelessWidget {
  const ShredBlurNumberDemo({super.key});

  @override
  Widget build(BuildContext context) => const ShredBlurNumber(autoPlay: true);
}
