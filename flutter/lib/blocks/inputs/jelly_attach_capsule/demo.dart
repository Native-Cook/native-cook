import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'jelly_attach_capsule.dart';

/// The capsule alone on pale lavender, centred in a 240 pt box (Swift's `ComponentStage`).
class JellyAttachCapsuleDemo extends StatelessWidget {
  const JellyAttachCapsuleDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: rgb(0xEEEAFE),
    child: const Center(
      child: SizedBox(
        height: 240,
        width: double.infinity,
        child: Center(child: JellyAttachCapsule(autoPlay: true)),
      ),
    ),
  );
}
