import 'package:flutter/widgets.dart';

import 'reeded_glass_reveal.dart';

/// The account screen behind reeded glass on the whole screen, playing its 8 s loop.
class ReededGlassRevealDemo extends StatelessWidget {
  const ReededGlassRevealDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFE5E4EC), child: ReededGlassReveal());
}
