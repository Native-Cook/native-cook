import 'package:flutter/widgets.dart';

import 'donut_flavour_picker.dart';

class DonutFlavourPickerDemo extends StatelessWidget {
  const DonutFlavourPickerDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const DonutFlavourPicker(autoPlay: true);
}
