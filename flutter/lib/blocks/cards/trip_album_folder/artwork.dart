import 'package:flutter/painting.dart';

/// A path from the absolute `M`, `L`, `Q`, `C` and `Z` commands of an SVG path, separated by spaces.
Path tripAlbumFolderOutline(String commands) {
  final tokens = commands.split(' ');
  final path = Path();
  var index = 0;
  Offset point() {
    final p = Offset(
      double.parse(tokens[index]),
      double.parse(tokens[index + 1]),
    );
    index += 2;
    return p;
  }

  while (index < tokens.length) {
    final command = tokens[index++];
    switch (command) {
      case 'M':
        final p = point();
        path.moveTo(p.dx, p.dy);
      case 'L':
        final p = point();
        path.lineTo(p.dx, p.dy);
      case 'Q':
        final c = point(), p = point();
        path.quadraticBezierTo(c.dx, c.dy, p.dx, p.dy);
      case 'C':
        final a = point(), b = point(), p = point();
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, p.dx, p.dy);
      default:
        path.close();
    }
  }
  return path;
}

/// The front of the folder, 252 × 190, with its tab on the upper left.
final tripAlbumFolderFront = tripAlbumFolderOutline(
  'M 0 16 Q 0 0 16 0 L 100 0 C 120 0 120 28 140 28 L 236 28 Q 252 28 252 44 L 252 174 '
  'Q 252 190 236 190 L 16 190 Q 0 190 0 174 Z',
);

/// A 54 × 50 stamp around its centre, with perforations bitten out of every side.
final tripAlbumFolderStamp = () {
  final holes = Path();
  for (var n = 0; n < 8; n++) {
    final x = -27 + 54 * (n + .5) / 8;
    holes
      ..addOval(Rect.fromLTWH(x - 2.2, -27.2, 4.4, 4.4))
      ..addOval(Rect.fromLTWH(x - 2.2, 22.8, 4.4, 4.4));
  }
  for (var n = 0; n < 7; n++) {
    final y = -25 + 50 * (n + .5) / 7;
    holes
      ..addOval(Rect.fromLTWH(-29.2, y - 2.2, 4.4, 4.4))
      ..addOval(Rect.fromLTWH(24.8, y - 2.2, 4.4, 4.4));
  }
  return Path.combine(
    PathOperation.difference,
    Path()..addRect(const Rect.fromLTWH(-27, -25, 54, 50)),
    holes,
  );
}();

/// A sticker drawn in a 60 × 56 box: the silhouette its white backing follows, then its coloured parts.
class TripAlbumFolderEmblemArt {
  TripAlbumFolderEmblemArt(this.outline, this.layers);
  final Path outline;
  final List<(Path, int)> layers;
}

final tripAlbumFolderGate = TripAlbumFolderEmblemArt(
  tripAlbumFolderOutline(
    'M 4 9 Q 30 15 56 9 L 54 17 L 51 24 L 51 29.5 L 46 29.5 L 47.5 52 L 12.5 52 L 14 29.5 L 9 29.5 '
    'L 9 24 L 6 17 Z',
  ),
  [
    (
      tripAlbumFolderOutline(
        'M 15.5 17 L 21.5 17 L 19.5 50 L 12.5 50 Z M 38.5 17 L 44.5 17 L 47.5 50 L 40.5 50 Z',
      ),
      0xe8452c,
    ),
    (
      tripAlbumFolderOutline(
        'M 9 24 L 51 24 L 51 29.5 L 9 29.5 Z M 27.5 18 L 32.5 18 L 32.5 24 L 27.5 24 Z',
      ),
      0xe8452c,
    ),
    (
      tripAlbumFolderOutline('M 4 9 Q 30 15 56 9 L 54 17 Q 30 21 6 17 Z'),
      0xe8452c,
    ),
    (
      tripAlbumFolderOutline(
        'M 4 9 Q 30 15 56 9 L 55.3 11.8 Q 30 17.6 4.7 11.8 Z',
      ),
      0x2a2a2e,
    ),
    (
      tripAlbumFolderOutline(
        'M 11.5 46.5 L 20.5 46.5 L 20.5 52 L 11.5 52 Z M 39.5 46.5 L 48.5 46.5 L 48.5 52 L 39.5 52 Z',
      ),
      0x2a2a2e,
    ),
  ],
);

final tripAlbumFolderPeak = TripAlbumFolderEmblemArt(
  tripAlbumFolderOutline('M 3 50 L 24 8 L 33.5 27 L 43 18 L 57 50 Z'),
  [
    (tripAlbumFolderOutline('M 26 50 L 43 18 L 57 50 Z'), 0x7fa0cf),
    (
      tripAlbumFolderOutline(
        'M 43 18 L 47.6 28.5 L 44.5 26.5 L 42 30 L 39.6 27 L 37.4 28.6 Z',
      ),
      0xdbe7f4,
    ),
    (tripAlbumFolderOutline('M 3 50 L 24 8 L 45 50 Z'), 0x3f66a3),
    (
      tripAlbumFolderOutline(
        'M 24 8 L 31.5 23 L 27.5 20.5 L 24 25.5 L 20.5 20.5 L 16.5 23 Z',
      ),
      0xdbe7f4,
    ),
  ],
);
