import 'package:flutter/widgets.dart';

import 'morph_otp_input.dart';

/// The code input on the whole screen, typing a wrong code and then the right one by itself.
class MorphOtpInputDemo extends StatelessWidget {
  const MorphOtpInputDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFF0C0D10),
    child: MorphOtpInput(autoPlay: true),
  );
}
