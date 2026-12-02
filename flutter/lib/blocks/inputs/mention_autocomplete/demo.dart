import 'package:flutter/widgets.dart';

import 'mention_autocomplete.dart';

/// The chat screen, full bleed (Swift's demo shows the block on the whole screen).
class MentionAutocompleteDemo extends StatelessWidget {
  const MentionAutocompleteDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const MentionAutocomplete(autoPlay: true);
}
