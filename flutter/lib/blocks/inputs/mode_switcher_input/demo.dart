import 'package:flutter/widgets.dart';

import 'mode_switcher_input.dart';

/// The composer on near-black, centred in a 420 pt band (Swift's `ComponentStage`).
class ModeSwitcherInputDemo extends StatelessWidget {
  const ModeSwitcherInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF0B0C12),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 420,
          width: double.infinity,
          child: ModeSwitcherInput(autoPlay: true),
        ),
      ),
    ),
  );
}
