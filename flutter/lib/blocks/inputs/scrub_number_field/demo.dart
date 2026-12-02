import 'package:flutter/widgets.dart';

import 'scrub_number_field.dart';

/// The block has the whole screen: the Adjust page of an invented camera app. In the 9 s film a
/// ghost finger scrubs Exposure, flicks Warmth, scrubs Vignette and double taps the photo to roll
/// the values back. Drag any value sideways to take over (the film returns 2 s after the last touch).
class ScrubNumberFieldDemo extends StatelessWidget {
  const ScrubNumberFieldDemo({super.key});

  @override
  Widget build(BuildContext context) => const ScrubNumberField();
}
