import 'package:flutter/widgets.dart';

import 'dice_roll_picker.dart';

/// The games-room screen on the whole screen, throwing the dice by itself.
class DiceRollPickerDemo extends StatelessWidget {
  const DiceRollPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const DiceRollPicker();
}
