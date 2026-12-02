import 'package:flutter/widgets.dart';

import 'pluck_string_harp.dart';

/// The harp alone in its dark room, playing by itself until a finger joins in.
class PluckStringHarpDemo extends StatelessWidget {
  const PluckStringHarpDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const ColoredBox(color: Color(0xFF050403), child: PluckStringHarp());
}
