import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

/// A place on a card.
class MoodCardShufflePlace {
  const MoodCardShufflePlace({
    required this.name,
    required this.region,
    required this.blurb,
    required this.photo,
  });

  final String name;

  /// Small caps line above the name, e.g. "Yên Bái · Vietnam".
  final String region;

  /// One sentence about the place; it is set on at most two lines.
  final String blurb;

  /// An Unsplash photo id (`photo-…`), landscape. The sample ids are bundled in `assets/`;
  /// any other id draws the card's warm grey (nothing loads from the network).
  final String photo;
}

/// A mood and its places (the deck always holds four cards; fewer are repeated).
class MoodCardShuffleMood {
  const MoodCardShuffleMood({required this.label, required this.places});

  final String label;
  final List<MoodCardShufflePlace> places;

  /// The Swift version's samples. Photos from Unsplash (the ids below, 800 px wide, the size the
  /// Swift version asks Unsplash for), bundled in `assets/` under their ids.
  static const samples = [
    MoodCardShuffleMood(
      label: 'Quiet',
      places: [
        MoodCardShufflePlace(
          name: 'Mù Cang Chải',
          region: 'Yên Bái · Vietnam',
          blurb:
              'Layered rice terraces, misty hills and slow mornings in the highlands.',
          photo: 'photo-1609412058473-c199497c3c5d',
        ),
        MoodCardShufflePlace(
          name: 'Black Forest',
          region: 'Baden · Germany',
          blurb:
              'Fog-soft spruce trails, wood-fired saunas and nobody in a hurry.',
          photo: 'photo-1732130318657-c8740c0f5215',
        ),
        MoodCardShufflePlace(
          name: 'Blue Ridge',
          region: 'Virginia · USA',
          blurb:
              'Ridge after ridge fading into blue, best seen from a porch at dusk.',
          photo: 'photo-1552152370-fb05b25ff17d',
        ),
        MoodCardShufflePlace(
          name: 'Trà Quế',
          region: 'Quảng Nam · Vietnam',
          blurb:
              'Bicycle lanes through the herb gardens, lanterns once the sun goes down.',
          photo: 'photo-1608335715837-1994a535d5c3',
        ),
      ],
    ),
    MoodCardShuffleMood(
      label: 'Nature',
      places: [
        MoodCardShufflePlace(
          name: 'Hoàng Su Phì',
          region: 'Hà Giang · Vietnam',
          blurb:
              'Terraces stacked like contour lines, bright green before the harvest.',
          photo: 'photo-1480996408299-fc0e830b5db1',
        ),
        MoodCardShufflePlace(
          name: 'Hoh Valley',
          region: 'Washington · USA',
          blurb: 'Moss-hung rainforest and rivers the colour of glacier milk.',
          photo: 'photo-1542273917363-3b1817f69a2d',
        ),
        MoodCardShufflePlace(
          name: 'Central Otago',
          region: 'South Island · New Zealand',
          blurb:
              'Rolling hills, open roads and quiet valleys stretching into the distance.',
          photo: 'photo-1612441804231-77a36b284856',
        ),
        MoodCardShufflePlace(
          name: 'Bieszczady',
          region: 'Podkarpacie · Poland',
          blurb:
              'Cloud pouring through old beech forest along the eastern border.',
          photo: 'photo-1488330890490-c291ecf62571',
        ),
      ],
    ),
    MoodCardShuffleMood(
      label: 'Artisanal Food',
      places: [
        MoodCardShufflePlace(
          name: 'Sa Pa',
          region: 'Lào Cai · Vietnam',
          blurb:
              'Hand-milled sticky rice, smoked pork and corn wine at the Sunday market.',
          photo: 'photo-1711060266983-92bd378c850c',
        ),
        MoodCardShufflePlace(
          name: 'Banaue',
          region: 'Ifugao · Philippines',
          blurb: 'Heirloom red rice grown on terraces two thousand years old.',
          photo: 'photo-1548710332-3e03e8220a79',
        ),
        MoodCardShufflePlace(
          name: 'Jatiluwih',
          region: 'Bali · Indonesia',
          blurb:
              'Farm kitchens cooking straight from the fields outside the window.',
          photo: 'photo-1715755455989-76413081ad10',
        ),
        MoodCardShufflePlace(
          name: 'Campo Imperatore',
          region: 'Abruzzo · Italy',
          blurb:
              "Shepherds' pecorino, saffron and lentils from the high plains.",
          photo: 'photo-1601281426795-9fedf41df8d1',
        ),
      ],
    ),
    MoodCardShuffleMood(
      label: 'Wild',
      places: [
        MoodCardShufflePlace(
          name: 'Dolomites',
          region: 'South Tyrol · Italy',
          blurb:
              'Limestone spires, iron-rung climbs and huts above the clouds.',
          photo: 'photo-1611080402167-ed75bae6df32',
        ),
        MoodCardShufflePlace(
          name: 'Julian Alps',
          region: 'Triglav · Slovenia',
          blurb:
              'Glacial valleys, emerald rivers and trails with no signal at all.',
          photo: 'photo-1610552050890-fe99536c2615',
        ),
        MoodCardShufflePlace(
          name: 'Tongass',
          region: 'Alaska · USA',
          blurb:
              'The wettest, wildest rainforest in the north, and bears on the shore.',
          photo: 'photo-1476362555312-ab9e108a0b7e',
        ),
        MoodCardShufflePlace(
          name: 'Huayhuash',
          region: 'Áncash · Peru',
          blurb:
              'Ten days of passes over 4,500 m, dawn turning the peaks pink.',
          photo: 'photo-1500964757637-c85e8a162699',
        ),
      ],
    ),
  ];

  /// Every mood padded (or trimmed) to exactly four places, as Swift's `normalised`.
  static List<MoodCardShuffleMood> normalise(List<MoodCardShuffleMood> moods) {
    final list = moods.where((m) => m.places.isNotEmpty).toList();
    final safe = list.isEmpty ? samples : list;
    return [
      for (final m in safe)
        MoodCardShuffleMood(
          label: m.label,
          places: [
            for (var i = 0; i < MoodCardShuffleMetrics.count; i++)
              m.places[i % m.places.length],
          ],
        ),
    ];
  }
}

/// A photo with its blurred, muted backdrop copy.
class MoodCardShufflePhoto {
  MoodCardShufflePhoto(this.image, this.blur);
  final ui.Image image;
  final ui.Image blur;
}

/// The bundled photos, decoded once, each with its backdrop made once (cover-fit into
/// 120 × 260 px, saturation 72 %, blurred with sigma 9 px), as Swift's `MoodCardShufflePhotos`.
abstract final class MoodCardShuffleResources {
  static final photos = <String, MoodCardShufflePhoto>{};
  static Future<void>? _loading;
  static bool ready = false;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final mood in MoodCardShuffleMood.samples) {
      for (final place in mood.places) {
        if (photos.containsKey(place.photo)) continue;
        final data = await rootBundle.load(
          'lib/blocks/cards/mood_card_shuffle/assets/${place.photo}.jpg',
        );
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        final blur = await _backdrop(image);
        photos[place.photo] = MoodCardShufflePhoto(image, blur);
      }
    }
    ready = true;
  }

  static Future<ui.Image> _backdrop(ui.Image image) async {
    const w = MoodCardShuffleMetrics.backdropW * 1.0;
    const h = MoodCardShuffleMetrics.backdropH * 1.0;
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final k = w / iw > h / ih ? w / iw : h / ih;
    final sw = w / k, sh = h / k;
    final crop = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
    const s = MoodCardShuffleMetrics.backdropSaturation;
    const r = (1 - s) * .2126, g = (1 - s) * .7152, b = (1 - s) * .0722;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const box = Rect.fromLTWH(0, 0, w, h);
    canvas.saveLayer(
      box,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: MoodCardShuffleMetrics.backdropBlur,
          sigmaY: MoodCardShuffleMetrics.backdropBlur,
          tileMode: TileMode.clamp,
        ),
    );
    canvas.drawImageRect(
      image,
      crop,
      box,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = const ColorFilter.matrix([
          r + s, g, b, 0, 0, //
          r, g + s, b, 0, 0, //
          r, g, b + s, 0, 0, //
          0, 0, 0, 1, 0, //
        ]),
    );
    canvas.restore();
    final picture = recorder.endRecording();
    final out = await picture.toImage(w.toInt(), h.toInt());
    picture.dispose();
    return out;
  }
}
