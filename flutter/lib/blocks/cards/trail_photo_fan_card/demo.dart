import 'package:flutter/widgets.dart';

import 'trail_photo_fan_card.dart';

/// The card on its sky blue stage, centred in a 620 pt box in the safe area (Swift's `ComponentStage`).
class TrailPhotoFanCardDemo extends StatelessWidget {
  const TrailPhotoFanCardDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF1F9FC4),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 620,
          width: double.infinity,
          child: Center(child: TrailPhotoFanCard()),
        ),
      ),
    ),
  );
}
