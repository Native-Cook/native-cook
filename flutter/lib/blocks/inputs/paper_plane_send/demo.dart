import 'package:flutter/widgets.dart';

import 'paper_plane_send.dart';

/// The chat full screen, as Swift's demo shows it.
class PaperPlaneSendDemo extends StatelessWidget {
  const PaperPlaneSendDemo({super.key});

  @override
  Widget build(BuildContext context) => const PaperPlaneSend(autoPlay: true);
}
