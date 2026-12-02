import 'package:flutter/widgets.dart';

import 'growing_composer_pill.dart';

/// The composer on its pastel panel, centred in a 460 pt box on a pale lavender stage.
class GrowingComposerPillDemo extends StatelessWidget {
  const GrowingComposerPillDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF1EFF8),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 460,
          width: double.infinity,
          child: Center(child: GrowingComposerPill(autoPlay: true)),
        ),
      ),
    ),
  );
}
