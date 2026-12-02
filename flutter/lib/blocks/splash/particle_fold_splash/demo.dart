import 'package:flutter/widgets.dart';

import 'particle_fold_splash.dart';

/// The splash full screen, under the status bar (Swift's `.ignoresSafeArea()`).
class ParticleFoldSplashDemo extends StatelessWidget {
  const ParticleFoldSplashDemo({super.key});

  @override
  Widget build(BuildContext context) => const ParticleFoldSplash();
}
