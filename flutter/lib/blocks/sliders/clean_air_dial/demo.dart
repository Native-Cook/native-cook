import 'package:flutter/widgets.dart';

import 'clean_air_dial.dart';

/// The purifier full screen, under the status bar as in the Swift demo.
class CleanAirDialDemo extends StatelessWidget {
  const CleanAirDialDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF121212), child: CleanAirDial());
}
