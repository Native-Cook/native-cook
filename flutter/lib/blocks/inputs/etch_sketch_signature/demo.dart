import 'package:flutter/widgets.dart';

import 'etch_sketch_signature.dart';

/// The signature pad alone, signing, shaking clear and signing again by itself.
class EtchSketchSignatureDemo extends StatelessWidget {
  const EtchSketchSignatureDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const EtchSketchSignature(autoPlay: true);
}
