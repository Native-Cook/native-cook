import 'package:flutter/widgets.dart';

import 'falling_word_stickers.dart';

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
class FallingWordStickersDemo extends StatelessWidget {
  const FallingWordStickersDemo({super.key});

  @override
  Widget build(BuildContext context) => const FallingWordStickers();
}
