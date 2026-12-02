import 'package:flutter/widgets.dart';

import 'spring_letters.dart';

/// The word on its pastel stage, being played with by itself until a finger joins in.
class SpringLettersDemo extends StatelessWidget {
  const SpringLettersDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFEFE8FB), child: SpringLetters());
}
