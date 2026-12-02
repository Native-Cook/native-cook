import 'package:flutter/widgets.dart';

import 'stay_booking_card.dart';

/// The card on its pale grey stage, in a 520 pt box centred in the safe area (Swift's `ComponentStage`).
class StayBookingCardDemo extends StatelessWidget {
  const StayBookingCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFECECEE),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: StayBookingCard(),
        ),
      ),
    ),
  );
}
