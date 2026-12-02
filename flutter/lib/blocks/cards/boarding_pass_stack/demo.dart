import 'package:flutter/widgets.dart';

import 'boarding_pass_stack.dart';

/// The stack on its dark backdrop, centred in the safe area.
class BoardingPassStackDemo extends StatelessWidget {
  const BoardingPassStackDemo({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF05070C),
    child: SafeArea(child: const Center(child: BoardingPassStack())),
  );
}
