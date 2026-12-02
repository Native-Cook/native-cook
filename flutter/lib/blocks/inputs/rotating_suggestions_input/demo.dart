import 'package:flutter/widgets.dart';

import 'rotating_suggestions_input.dart';

/// The composer centred on a grey page, rotating and sending suggestions by itself.
class RotatingSuggestionsInputDemo extends StatelessWidget {
  const RotatingSuggestionsInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFE4E4E9),
    child: Center(child: RotatingSuggestionsInput()),
  );
}
