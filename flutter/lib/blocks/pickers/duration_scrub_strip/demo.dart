import 'package:flutter/widgets.dart';

import 'duration_scrub_strip.dart';

/// The strip on its near-black stage, in a 200 pt box centred in the safe area (Swift's `ComponentStage`).
class DurationScrubStripDemo extends StatelessWidget {
  const DurationScrubStripDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF161616),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 200,
          width: double.infinity,
          child: Center(child: DurationScrubStrip()),
        ),
      ),
    ),
  );
}
