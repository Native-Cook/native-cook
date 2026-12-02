import 'package:flutter/widgets.dart';

import 'rgb_glitch_headline.dart';

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
class RgbGlitchHeadlineDemo extends StatelessWidget {
  const RgbGlitchHeadlineDemo({super.key});

  @override
  Widget build(BuildContext context) => const RgbGlitchHeadline(autoPlay: true);
}
