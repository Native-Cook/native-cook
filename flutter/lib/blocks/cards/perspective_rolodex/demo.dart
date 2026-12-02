import 'package:flutter/widgets.dart';

import 'perspective_rolodex.dart';

/// The rolodex alone on a black screen, turning by itself.
class PerspectiveRolodexDemo extends StatelessWidget {
  const PerspectiveRolodexDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF000000),
    child: SizedBox.expand(child: PerspectiveRolodex()),
  );
}
