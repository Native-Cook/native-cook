import 'package:flutter/widgets.dart';

import 'attachment_tray_input.dart';

/// The composer on a white stage, centred in a 400 pt box in the safe area (Swift's `ComponentStage`).
class AttachmentTrayInputDemo extends StatelessWidget {
  const AttachmentTrayInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFFFFFFF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 400,
          width: double.infinity,
          child: Center(child: AttachmentTrayInput()),
        ),
      ),
    ),
  );
}
