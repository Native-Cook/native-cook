import 'package:flutter/widgets.dart';

import 'rpg_inventory.dart';

class RpgInventoryDemo extends StatelessWidget {
  const RpgInventoryDemo({super.key});
  @override
  Widget build(BuildContext context) => const RpgInventory(autoPlay: true);
}
