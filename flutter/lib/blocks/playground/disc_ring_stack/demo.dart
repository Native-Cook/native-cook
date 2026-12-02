import 'package:flutter/widgets.dart';

import 'disc_ring_stack.dart';

/// Swift's demo: the token wall full screen, playing by itself.
class DiscRingStackDemo extends StatelessWidget {
  const DiscRingStackDemo({super.key});

  static const double loop = DiscRingStack.loop;

  @override
  Widget build(BuildContext context) => const DiscRingStack();
}
