import 'package:flutter/widgets.dart';

import 'slash_command_input.dart';

/// The prompt field alone on near-black, centred in a 440 pt box (Swift's `ComponentStage`).
class SlashCommandInputDemo extends StatelessWidget {
  const SlashCommandInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF141414),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: Center(child: SlashCommandInput(autoPlay: true)),
        ),
      ),
    ),
  );
}
