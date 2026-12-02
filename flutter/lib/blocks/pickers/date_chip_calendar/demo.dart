import 'package:flutter/widgets.dart';

import 'date_chip_calendar.dart';

/// The booking form full screen, under the status bar as in the Swift demo.
class DateChipCalendarDemo extends StatelessWidget {
  const DateChipCalendarDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFFEEF2EF), child: DateChipCalendar());
}
