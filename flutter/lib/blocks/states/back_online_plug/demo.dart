import 'package:flutter/widgets.dart';

import 'back_online_plug.dart';

/// The offline screen edge to edge, the film playing by itself.
class BackOnlinePlugDemo extends StatelessWidget {
  const BackOnlinePlugDemo({super.key});

  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(child: BackOnlinePlug(autoPlay: true));
}
