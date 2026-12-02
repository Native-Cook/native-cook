import 'package:flutter/widgets.dart';

import 'postage_stamp_reveal.dart';

/// The panel on its pale blue backdrop, in a 520 pt box centred in the safe area (Swift's
/// `ComponentStage`).
class PostageStampRevealDemo extends StatelessWidget {
  const PostageStampRevealDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFC8D9F0),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: PostageStampReveal(),
        ),
      ),
    ),
  );
}
