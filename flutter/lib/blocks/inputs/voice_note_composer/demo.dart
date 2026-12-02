import 'package:flutter/widgets.dart';

import 'voice_note_composer.dart';

/// The composer on its sunset panel, centred in a 340 pt box on a dark slate stage.
class VoiceNoteComposerDemo extends StatelessWidget {
  const VoiceNoteComposerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF161D27),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 340,
          width: double.infinity,
          child: Center(child: VoiceNoteComposer(autoPlay: true)),
        ),
      ),
    ),
  );
}
