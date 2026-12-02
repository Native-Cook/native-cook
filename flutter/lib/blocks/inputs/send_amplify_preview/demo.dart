import 'package:flutter/widgets.dart';

import 'send_amplify_preview.dart';

/// The effect preview on the whole screen, playing the four effects in turn by itself.
class SendAmplifyPreviewDemo extends StatelessWidget {
  const SendAmplifyPreviewDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const SendAmplifyPreview(autoPlay: true);
}
