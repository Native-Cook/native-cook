import 'package:flutter/widgets.dart';

import 'smart_token_input.dart';

/// The composer alone on light grey, centred in a 260 pt box (Swift's `ComponentStage`).
class SmartTokenInputDemo extends StatelessWidget {
  const SmartTokenInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFCFD4D9),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 260,
          width: double.infinity,
          child: Center(child: SmartTokenInput(autoPlay: true)),
        ),
      ),
    ),
  );
}
