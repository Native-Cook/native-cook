import 'package:flutter/widgets.dart';

import 'trip_album_folder.dart';

/// The folder on its very light grey stage, in a 440 pt box centred in the safe area (Swift's
/// `ComponentStage`).
class TripAlbumFolderDemo extends StatelessWidget {
  const TripAlbumFolderDemo({super.key});

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: Color(0xFFF5F5F6),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 440,
          width: double.infinity,
          child: TripAlbumFolder(),
        ),
      ),
    ),
  );
}
