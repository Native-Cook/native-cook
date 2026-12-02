import 'package:flutter/widgets.dart';

import 'glow_border_chatbar.dart';

/// The bar alone on black, centred in a 300 pt box (Swift's `ComponentStage`).
class GlowBorderChatbarDemo extends StatelessWidget {
  const GlowBorderChatbarDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF000000),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 300,
          width: double.infinity,
          child: Center(child: GlowBorderChatbar(autoPlay: true)),
        ),
      ),
    ),
  );
}
