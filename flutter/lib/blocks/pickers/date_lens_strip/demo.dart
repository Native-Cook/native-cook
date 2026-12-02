import 'package:flutter/widgets.dart';

import 'date_lens_strip.dart';

/// The strip on its pale grey stage, in a 220 pt box centred in the safe area (Swift's `ComponentStage`).
class DateLensStripDemo extends StatelessWidget {
  const DateLensStripDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE6E6E8),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 220,
          width: double.infinity,
          child: Center(child: DateLensStrip()),
        ),
      ),
    ),
  );
}
