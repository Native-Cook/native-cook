import 'package:flutter/widgets.dart';

import 'fanned_guide_cards.dart';

/// The fan on its pale backdrop, in a 520 pt box centred in the safe area (Swift's `ComponentStage`).
class FannedGuideCardsDemo extends StatelessWidget {
  const FannedGuideCardsDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF0F2EF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: FannedGuideCards(),
        ),
      ),
    ),
  );
}
