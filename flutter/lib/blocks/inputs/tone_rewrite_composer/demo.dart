import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'tone_rewrite_composer.dart';

/// The sheet on pale blue, centred in a 420 pt box (Swift's `ComponentStage`).
class ToneRewriteComposerDemo extends StatelessWidget {
  const ToneRewriteComposerDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: ToneRewriteComposerPalette.backdrop,
    child: const SafeArea(
      child: Center(
        child: SizedBox(
          height: 420,
          width: double.infinity,
          child: Center(child: ToneRewriteComposer()),
        ),
      ),
    ),
  );
}
