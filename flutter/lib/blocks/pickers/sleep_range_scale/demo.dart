import 'package:flutter/widgets.dart';

import 'sleep_range_scale.dart';

/// The sheet on its lilac-grey stage, in a 460 pt box centred in the safe area (Swift's `ComponentStage`).
class SleepRangeScaleDemo extends StatelessWidget {
  const SleepRangeScaleDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFCFCDD8),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 460,
          width: double.infinity,
          child: SleepRangeScale(),
        ),
      ),
    ),
  );
}
