import 'package:flutter/widgets.dart';

import 'typed_destination_card.dart';

/// The card on its warm paper stage, in a 520 pt box centred in the safe area (Swift's
/// `ComponentStage`).
class TypedDestinationCardDemo extends StatelessWidget {
  const TypedDestinationCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF5F3EE),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: TypedDestinationCard(),
        ),
      ),
    ),
  );
}
