import 'package:flutter/widgets.dart';

import 'cheese_drip_burger.dart';

/// The poster full screen, under the status bar (Swift's `.ignoresSafeArea()`).
class CheeseDripBurgerDemo extends StatelessWidget {
  const CheeseDripBurgerDemo({super.key});

  @override
  Widget build(BuildContext context) => const CheeseDripBurger();
}
