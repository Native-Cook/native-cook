import 'package:flutter/widgets.dart';

import 'disc_tray_picker.dart';

/// The picker on its pale stage, in a 660 pt box centred in the safe area (Swift's `ComponentStage`).
class DiscTrayPickerDemo extends StatelessWidget {
  const DiscTrayPickerDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFEFEFEF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 660,
          width: double.infinity,
          child: Center(child: DiscTrayPicker()),
        ),
      ),
    ),
  );
}
