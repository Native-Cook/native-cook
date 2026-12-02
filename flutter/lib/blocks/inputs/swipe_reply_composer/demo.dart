import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'swipe_reply_composer.dart';

/// The panel on near-black, centred in a 500 pt box (Swift's `ComponentStage`).
class SwipeReplyComposerDemo extends StatelessWidget {
  const SwipeReplyComposerDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: SwipeReplyComposerPalette.backdrop,
    child: const SafeArea(
      child: Center(
        child: SizedBox(
          height: 500,
          width: double.infinity,
          child: Center(child: SwipeReplyComposer()),
        ),
      ),
    ),
  );
}
