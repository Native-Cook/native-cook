import 'package:flutter/widgets.dart';

import 'paste_places_import.dart';

/// The import screen full screen, playing its loop.
class PastePlacesImportDemo extends StatelessWidget {
  const PastePlacesImportDemo({super.key});

  @override
  Widget build(BuildContext context) => const PastePlacesImport(autoPlay: true);
}
