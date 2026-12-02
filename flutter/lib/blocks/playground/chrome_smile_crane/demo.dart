import 'package:flutter/widgets.dart';

import 'chrome_smile_crane.dart';

/// Swift's demo: the crane full screen, playing its catch-and-deliver loop by itself.
class ChromeSmileCraneDemo extends StatelessWidget {
  const ChromeSmileCraneDemo({super.key});

  static const double loop = ChromeSmileCrane.loop;

  @override
  Widget build(BuildContext context) => const ChromeSmileCrane();
}
