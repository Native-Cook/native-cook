import 'package:flutter/widgets.dart';

import 'particle_word_morph.dart';

/// The particle words alone on their night, cycling by themselves.
class ParticleWordMorphDemo extends StatelessWidget {
  const ParticleWordMorphDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF060A1C),
    child: ParticleWordMorph(autoPlay: true),
  );
}
