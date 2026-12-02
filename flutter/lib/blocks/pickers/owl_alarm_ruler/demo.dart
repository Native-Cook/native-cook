import 'package:flutter/widgets.dart';

import 'owl_alarm_ruler.dart';

/// The alarm step full screen, edge to edge (Swift lays it out under the safe area insets).
class OwlAlarmRulerDemo extends StatelessWidget {
  const OwlAlarmRulerDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFEDEDED), child: OwlAlarmRuler());
}
