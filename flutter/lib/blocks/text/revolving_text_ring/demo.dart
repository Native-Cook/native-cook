import 'package:flutter/widgets.dart';

import 'revolving_text_ring.dart';

/// The poster fills the screen and keeps the status bar, so it is shown without a stage.
class RevolvingTextRingDemo extends StatelessWidget {
  const RevolvingTextRingDemo({super.key});

  @override
  Widget build(BuildContext context) => const RevolvingTextRing(autoPlay: true);
}
