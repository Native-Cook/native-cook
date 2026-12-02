import 'dart:ui' as ui;

part 'samples.dart';

enum BentoFaceKind { photo, stat, quote, map }

/// What a tile shows in the grid, and what it grows into at the top of its page.
class BentoFace {
  const BentoFace.photo(this.photo)
    : kind = BentoFaceKind.photo,
      value = '',
      unit = '',
      label = '',
      text = '',
      by = '',
      place = '',
      stops = 0;
  const BentoFace.stat({
    required this.value,
    required this.unit,
    required this.label,
  }) : kind = BentoFaceKind.stat,
       photo = '',
       text = '',
       by = '',
       place = '',
       stops = 0;
  const BentoFace.quote({required this.text, required this.by})
    : kind = BentoFaceKind.quote,
      photo = '',
      value = '',
      unit = '',
      label = '',
      place = '',
      stops = 0;
  const BentoFace.map({required this.place, required this.stops})
    : kind = BentoFaceKind.map,
      photo = '',
      value = '',
      unit = '',
      label = '',
      text = '',
      by = '';

  final BentoFaceKind kind;
  final String photo, value, unit, label, text, by, place;
  final int stops;
}

/// One field note: a tile on the 4 × 4 grid and the page it opens into.
class BentoNote {
  const BentoNote({
    required this.id,
    required this.col,
    required this.row,
    required this.cols,
    required this.rows,
    required this.face,
    required this.kicker,
    required this.title,
    required this.byline,
    required this.lead,
    required this.body,
    required this.pull,
    required this.pair,
    required this.outro,
  });

  final String id;
  final int col, row, cols, rows;
  final BentoFace face;
  final String kicker, title, byline, lead, pull, outro;
  final List<String> body, pair;

  static const columns = 4, gridRows = 4;
  static const samples = _samples;
}

/// The photos, bundled at the size they are shown (Swift fetches them from Unsplash), decoded
/// once and keyed by their Unsplash id.
abstract final class BentoPhotos {
  static const _dir = 'lib/blocks/cards/bento_expand_grid/assets';
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;

  /// True once every photo is decoded.
  static bool loaded = false;

  static Future<void> load() => _loading ??= () async {
    final ids = <String>[
      for (final note in BentoNote.samples)
        if (note.face.kind == BentoFaceKind.photo) note.face.photo,
      for (final note in BentoNote.samples) ...note.pair,
    ];
    for (final id in ids) {
      final buffer = await ui.ImmutableBuffer.fromAsset('$_dir/$id.webp');
      final codec = await ui.instantiateImageCodecFromBuffer(buffer);
      final frame = await codec.getNextFrame();
      codec.dispose();
      images[id] = frame.image;
    }
    loaded = true;
  }();
}
