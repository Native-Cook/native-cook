import 'dart:ui' as ui;

import 'package:flutter/services.dart';

class ExpandingTripCardDay {
  const ExpandingTripCardDay(
    this.label,
    this.date,
    this.activity,
    this.duration,
    this.distance,
  );
  final String label, date, activity, duration, distance;
}

class ExpandingTripCardTrip {
  const ExpandingTripCardTrip({
    required this.title,
    required this.dates,
    required this.length,
    this.lengthUnit = 'DAYS',
    this.arrivalLabel = 'ARRIVAL',
    required this.arrivalPlace,
    required this.arrivalTime,
    required this.photo,
    required this.tint,
    required this.days,
  });

  /// The name in capitals; a line break splits it over two lines.
  final String title, dates;

  /// The number in the pink badge, and the word under it.
  final String length, lengthUnit;
  final String arrivalLabel, arrivalPlace, arrivalTime;

  /// The bundled photo's id (the reference loads the same Unsplash photo by this id), and the flat
  /// colour shown under it.
  final String photo;
  final int tint;

  /// The day cards shown once the trip is open.
  final List<ExpandingTripCardDay> days;
}

/// The reference's photos, fetched once at 900 px wide and bundled; nothing loads from the network.
abstract final class ExpandingTripCardPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == expandingTripCardTrips.length;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final trip in expandingTripCardTrips) {
      final data = await rootBundle.load(
        'lib/blocks/cards/expanding_trip_card/assets/photo-${trip.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[trip.photo] = (await codec.getNextFrame()).image;
    }
  }
}

const expandingTripCardTrips = [
  ExpandingTripCardTrip(
    title: 'SEILAND\nNORWAY',
    dates: '3 AUG - 9 AUG',
    length: '6',
    arrivalPlace: 'OSLO LUFTHAVN',
    arrivalTime: '3 Aug, 12:00 PM',
    photo: '1464822759023-fed622ff2c3b',
    tint: 0x6F8AA0,
    days: [
      ExpandingTripCardDay('DAY 1', '3 Aug.', 'Hiking', '8 hours', '22 km'),
      ExpandingTripCardDay('DAY 2', '4 Aug.', 'Kayaking', '5 hours', '14 km'),
      ExpandingTripCardDay('DAY 3', '5 Aug.', 'Fishing', '4 hours', '6 km'),
    ],
  ),
  ExpandingTripCardTrip(
    title: 'MALLORCA\nSPAIN',
    dates: '18 AUG - 25 AUG',
    length: '7',
    arrivalPlace: 'PALMA DE MALLORCA',
    arrivalTime: '18 Aug, 9:40 AM',
    photo: '1506929562872-bb421503ef21',
    tint: 0x3FB3B8,
    days: [
      ExpandingTripCardDay('DAY 1', '18 Aug.', 'Sailing', '6 hours', '30 km'),
      ExpandingTripCardDay(
        'DAY 2',
        '19 Aug.',
        'Snorkelling',
        '3 hours',
        '2 km',
      ),
      ExpandingTripCardDay('DAY 3', '20 Aug.', 'Cycling', '5 hours', '48 km'),
    ],
  ),
  ExpandingTripCardTrip(
    title: 'DOLOMITES\nITALY',
    dates: '2 SEP - 8 SEP',
    length: '6',
    arrivalPlace: 'VENICE MARCO POLO',
    arrivalTime: '2 Sep, 2:15 PM',
    photo: '1501785888041-af3ef285b470',
    tint: 0x4AA39C,
    days: [
      ExpandingTripCardDay('DAY 1', '2 Sep.', 'Rowing', '2 hours', '4 km'),
      ExpandingTripCardDay('DAY 2', '3 Sep.', 'Hiking', '7 hours', '18 km'),
      ExpandingTripCardDay('DAY 3', '4 Sep.', 'Climbing', '6 hours', '9 km'),
    ],
  ),
];
