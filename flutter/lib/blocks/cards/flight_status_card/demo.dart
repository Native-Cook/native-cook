import 'package:flutter/widgets.dart';

import 'flight_status_card.dart';

/// The card on a light grey stage, 420 pt tall, centred in the safe area.
class FlightStatusCardDemo extends StatelessWidget {
  const FlightStatusCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF1F1F1),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 420,
          width: double.infinity,
          child: Center(child: FlightStatusCard(autoPlay: true)),
        ),
      ),
    ),
  );
}
