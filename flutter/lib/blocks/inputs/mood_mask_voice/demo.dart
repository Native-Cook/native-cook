import 'package:flutter/widgets.dart';

import 'mood_mask_voice.dart';

/// The mask full screen, as Swift's demo shows it.
class MoodMaskVoiceDemo extends StatelessWidget {
  const MoodMaskVoiceDemo({super.key});

  @override
  Widget build(BuildContext context) => const MoodMaskVoice(autoPlay: true);
}
