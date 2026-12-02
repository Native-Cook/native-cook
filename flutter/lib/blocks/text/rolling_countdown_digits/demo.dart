import 'package:flutter/widgets.dart';

import 'rolling_countdown_digits.dart';

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
class RollingCountdownDigitsDemo extends StatelessWidget {
  const RollingCountdownDigitsDemo({super.key});

  @override
  Widget build(BuildContext context) => const RollingCountdownDigits();
}
