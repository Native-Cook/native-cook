import 'package:flutter/widgets.dart';

import 'lens_volume_slider.dart';

/// The speaker plate full bleed, as Swift's demo shows it.
class LensVolumeSliderDemo extends StatelessWidget {
  const LensVolumeSliderDemo({super.key});

  @override
  Widget build(BuildContext context) => const LensVolumeSlider(autoPlay: true);
}
