import 'package:flutter/widgets.dart';

import 'neon_signature_write.dart';

/// The block fills the screen and keeps the status bar, so it is shown without a stage.
class NeonSignatureWriteDemo extends StatelessWidget {
  const NeonSignatureWriteDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const NeonSignatureWrite(autoPlay: true);
}
