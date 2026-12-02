import 'package:flutter/widgets.dart';

import 'tumble_card_routine.dart';

/// The routine screen full screen, playing its loop.
class TumbleCardRoutineDemo extends StatelessWidget {
  const TumbleCardRoutineDemo({super.key});

  @override
  Widget build(BuildContext context) => const TumbleCardRoutine(autoPlay: true);
}
