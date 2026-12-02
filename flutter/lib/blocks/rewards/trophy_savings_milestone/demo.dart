import 'package:flutter/widgets.dart';

import 'trophy_savings_milestone.dart';

/// The milestone screen full screen.
class TrophySavingsMilestoneDemo extends StatelessWidget {
  const TrophySavingsMilestoneDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFEFEFEF),
    child: TrophySavingsMilestone(autoPlay: true),
  );
}
