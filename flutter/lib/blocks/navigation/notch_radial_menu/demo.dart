import 'package:flutter/widgets.dart';

import 'notch_radial_menu.dart';

/// The bar on its deep violet stage, in a 440 pt box centred in the safe area (Swift's `ComponentStage`).
class NotchRadialMenuDemo extends StatelessWidget {
  const NotchRadialMenuDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF120B24),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: NotchRadialMenu(),
        ),
      ),
    ),
  );
}
