import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'motion.dart';

class StayBookingCardStay {
  const StayBookingCardStay({
    required this.name,
    required this.address,
    required this.beds,
    required this.baths,
    required this.area,
    required this.price,
    required this.photo,
    required this.tint,
  });

  final String name, address;
  final int beds, baths;

  /// Floor area in square feet.
  final int area;

  /// Price per night in whole dollars.
  final int price;

  /// The bundled photo's id (the reference loads the same Unsplash photo by this id).
  final String photo;

  /// The deep colour the photo sinks into under the texts; also shown flat until the photo arrives.
  final int tint;
}

const stayBookingCardStays = [
  StayBookingCardStay(
    name: 'The Hill Guest House',
    address: 'Alpweg 12, Lauterbrunnen, 3822',
    beds: 2,
    baths: 1,
    area: 1150,
    price: 620,
    photo: '1464822759023-fed622ff2c3b',
    tint: 0x2f4a1c,
  ),
  StayBookingCardStay(
    name: 'Casa Caldera',
    address: 'Nomikou 7, Oia, Santorini 847 02',
    beds: 3,
    baths: 2,
    area: 1480,
    price: 895,
    photo: '1570077188670-e3a8d69ac5ff',
    tint: 0x1c3a5e,
  ),
  StayBookingCardStay(
    name: 'Lagoon Water Villa',
    address: 'Jetty 3, Baa Atoll, Maldives',
    beds: 1,
    baths: 1,
    area: 920,
    price: 740,
    photo: '1573843981267-be1999ff37cd',
    tint: 0x0e4a52,
  ),
];

/// The reference's photos, fetched once at 792 × 660 px and bundled (nothing loads from the
/// network), and a blurred copy of each baked at load.
abstract final class StayBookingCardPhotos {
  static final images = <String, ui.Image>{};
  static final blurred = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => blurred.length == stayBookingCardStays.length;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final stay in stayBookingCardStays) {
      final data = await rootBundle.load(
        'lib/blocks/cards/stay_booking_card/assets/photo-${stay.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      final image = (await codec.getNextFrame()).image;
      images[stay.photo] = image;
      blurred[stay.photo] = await _blur(image);
    }
  }

  /// The photo frame (528 × 440 pt) at 1.5 px per point, blurred as SwiftUI's `.blur(radius: 14)`
  /// (transparent past its edges).
  static Future<ui.Image> _blur(ui.Image image) async {
    const k = 1.5;
    const w = StayBookingCardMotion.photoWidth,
        h = StayBookingCardMotion.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(k);
    canvas.saveLayer(
      const Rect.fromLTWH(0, 0, w, h),
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: StayBookingCardMotion.blur,
          sigmaY: StayBookingCardMotion.blur,
          tileMode: TileMode.decal,
        ),
    );
    paintCover(canvas, image, const Rect.fromLTWH(0, 0, w, h));
    canvas.restore();
    final picture = recorder.endRecording();
    final out = await picture.toImage((w * k).round(), (h * k).round());
    picture.dispose();
    return out;
  }
}

final _coverPaint = Paint()..filterQuality = FilterQuality.medium;

/// `scaledToFill()` into [rect].
void paintCover(Canvas canvas, ui.Image image, Rect rect, [Paint? paint]) {
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final s = (rect.width / iw) > (rect.height / ih)
      ? rect.width / iw
      : rect.height / ih;
  final sw = rect.width / s, sh = rect.height / s;
  canvas.drawImageRect(
    image,
    Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
    rect,
    paint ?? _coverPaint,
  );
}
