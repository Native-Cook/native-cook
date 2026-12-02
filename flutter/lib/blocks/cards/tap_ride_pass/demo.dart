import 'package:flutter/widgets.dart';

import 'tap_ride_pass.dart';

/// The complete 9 s card-read and ticket-print loop, full bleed.
class TapRidePassDemo extends StatelessWidget {
  const TapRidePassDemo({super.key});

  @override
  Widget build(BuildContext context) => const TapRidePass(autoPlay: true);
}
