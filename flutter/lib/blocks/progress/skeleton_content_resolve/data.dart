import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';

/// The two feeds of Hearth, an invented podcast app, and its drawn covers.
enum ScrMotif { sun, rings, bars, stripes, dots, arc, steps }

class ScrCover {
  const ScrCover(this.motif, this.ground, this.ink, this.accent);
  final ScrMotif motif;
  final List<int> ground;
  final int ink;
  final int accent;
}

class ScrEpisode {
  const ScrEpisode(this.title, this.show, this.minutes, this.day, this.cover);
  final String title;
  final String show;
  final int minutes;
  final String day;
  final ScrCover cover;
}

class ScrFeed {
  const ScrFeed(
    this.eyebrow,
    this.title,
    this.show,
    this.minutes,
    this.cover,
    this.episodes,
  );
  final String eyebrow;
  final List<String> title;
  final String show;
  final int minutes;
  final ScrCover cover;
  final List<ScrEpisode> episodes;
}

abstract final class ScrData {
  static const feeds = [
    ScrFeed(
      'New this week',
      ['The Long Way', 'Round the Coast'],
      'Salt & Signal',
      42,
      ScrCover(
        ScrMotif.sun,
        [0xf2b36b, 0xe9824a, 0xb4472f],
        0x2c2233,
        0xfbe3b0,
      ),
      [
        ScrEpisode(
          'How Bread Learned to Rise',
          'Crumb Theory',
          31,
          'Today',
          ScrCover(
            ScrMotif.bars,
            [0xe8dcc4, 0xd9c7a3, 0xc6ae84],
            0x5a3d24,
            0xb8552f,
          ),
        ),
        ScrEpisode(
          'Field Guide to Night Trains',
          'Slow Departures',
          54,
          'Mon',
          ScrCover(
            ScrMotif.rings,
            [0x274046, 0x1e3138, 0x15232a],
            0x7fb6a8,
            0xf0c987,
          ),
        ),
        ScrEpisode(
          'The Map That Was Wrong',
          'Paper Coasts',
          27,
          'Sun',
          ScrCover(
            ScrMotif.stripes,
            [0xd7e0d2, 0xb9cdb8, 0x93b19b],
            0x2f4a43,
            0xf3ead7,
          ),
        ),
        ScrEpisode(
          'Notes From a Quiet Kitchen',
          'Hearthside',
          38,
          'Fri',
          ScrCover(
            ScrMotif.arc,
            [0x3a2430, 0x532b33, 0x7a3a32],
            0xf08a4b,
            0xf6d7a6,
          ),
        ),
      ],
    ),
    ScrFeed(
      'Fresh for you',
      ['Small Hours,', 'Big Weather'],
      'Overcast Club',
      36,
      ScrCover(
        ScrMotif.rings,
        [0x31405f, 0x27324d, 0x1a2136],
        0x9fb4e8,
        0xf2c36b,
      ),
      [
        ScrEpisode(
          'Why Rivers Bend',
          'Loose Gravel',
          44,
          'Today',
          ScrCover(
            ScrMotif.steps,
            [0xcfe0dc, 0xa9c9c4, 0x7fada9],
            0x1f4a4c,
            0xf5efe0,
          ),
        ),
        ScrEpisode(
          'Last Orchard on the Line',
          'Branch Lines',
          58,
          'Today',
          ScrCover(
            ScrMotif.dots,
            [0xf0d9a8, 0xe6bf78, 0xd99f52],
            0x6b3a1d,
            0xfff3d6,
          ),
        ),
        ScrEpisode(
          'Letters to a Lost Umbrella',
          'Odd Post',
          22,
          'Tue',
          ScrCover(
            ScrMotif.sun,
            [0xe6c9d0, 0xcf9fb0, 0xa86d8a],
            0x3c2340,
            0xfbe9d2,
          ),
        ),
        ScrEpisode(
          'Tuning a House by Ear',
          'Room Tone',
          49,
          'Sat',
          ScrCover(
            ScrMotif.bars,
            [0x2b2a3f, 0x39355a, 0x4d4378],
            0xb9a8f0,
            0xf2c9a0,
          ),
        ),
      ],
    ),
  ];

  static const nowPlaying = ScrCover(
    ScrMotif.dots,
    [0x20424a, 0x17323a, 0x10242b],
    0x8fd0c4,
    0xf0c987,
  );

  // Bar widths while loading: fixed per slot, so the skeleton never shows what is coming.
  static const eyebrowBar = 88.0;
  static const titleABar = 132.0;
  static const titleBBar = 164.0;
  static const metaBar = 124.0;
  static const playBar = 86.0;
  static const rowTitleBars = [172.0, 204.0, 150.0, 186.0];
  static const rowMetaBars = [118.0, 96.0, 132.0, 104.0];
  static const dayBar = 34.0;
}

final _art = <(ScrCover, double), ui.Picture>{};

/// One cover in a size × size box (a three-stop ground, a motif, a soft light from the top left),
/// recorded once per cover and size.
ui.Picture scrCoverArt(ScrCover spec, double size) =>
    _art[(spec, size)] ??= _record(spec, size);

double _hash(int i) {
  final x = math.sin(i * 12.9898 + 4.1414) * 43758.5453;
  return x - x.floorToDouble();
}

ui.Picture _record(ScrCover spec, double s) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final box = Rect.fromLTWH(0, 0, s, s);
  final paint = Paint()
    ..shader = ui.Gradient.linear(
      Offset(s * .1, 0),
      Offset(s * .25, s),
      [rgb(spec.ground[0]), rgb(spec.ground[1]), rgb(spec.ground[2])],
      [0, .55, 1],
    );
  canvas.drawRect(box, paint);
  Paint fill(int hex, [double a = 1]) => Paint()..color = rgb(hex, a);
  void circle(double cx, double cy, double r, Paint p) =>
      canvas.drawCircle(Offset(cx, cy), r, p);
  switch (spec.motif) {
    case ScrMotif.sun:
      circle(s * .6, s * .44, s * .21, fill(spec.accent));
      canvas.drawRect(Rect.fromLTWH(0, s * .62, s, s * .4), fill(spec.ink));
      canvas.drawRect(
        Rect.fromLTWH(s * .35, s * .7, s * .5, s * .02),
        fill(spec.accent, .5),
      );
      canvas.drawRect(
        Rect.fromLTWH(s * .43, s * .78, s * .34, s * .02),
        fill(spec.accent, .32),
      );
      canvas.drawRect(
        Rect.fromLTWH(s * .5, s * .86, s * .2, s * .02),
        fill(spec.accent, .18),
      );
    case ScrMotif.rings:
      const radii = [.2, .36, .52, .68, .84];
      for (var i = 0; i < radii.length; i++) {
        // Core Graphics strokes the ellipse's own outline (centred on the radius).
        circle(
          s * .3,
          s * .74,
          s * radii[i],
          fill(spec.ink, .95 - i * .16)
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * .028,
        );
      }
      circle(s * .3, s * .74, s * .085, fill(spec.accent));
    case ScrMotif.bars:
      for (var i = 0; i < 6; i++) {
        final h = s * (.22 + .5 * _hash(i + 3));
        final bw = s * .085;
        final rect = Rect.fromLTWH(
          s * .16 + i * s * .122,
          s * .5 - h / 2,
          bw,
          h,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(bw / 2)),
          fill(i == 2 ? spec.accent : spec.ink),
        );
      }
    case ScrMotif.stripes:
      canvas
        ..save()
        ..translate(s / 2, s / 2)
        ..rotate(-.6)
        ..translate(-s / 2, -s / 2);
      for (var i = 0; i < 7; i++) {
        final alpha = i == 3 ? 1.0 : .85 - .08 * (i - 3).abs();
        final rect = Rect.fromLTWH(
          -s * .3,
          s * .08 + i * s * .135,
          s * 1.6,
          s * .07,
        );
        canvas.drawRect(rect, fill(i == 3 ? spec.accent : spec.ink, alpha));
      }
      canvas.restore();
    case ScrMotif.dots:
      for (var i = 0; i < 16; i++) {
        final col = (i % 4).toDouble();
        final row = (i ~/ 4).toDouble();
        final big = _hash(i + 11);
        final alpha = i == 6 ? 1.0 : .55 + .4 * big;
        circle(
          s * (.2 + col * .2),
          s * (.2 + row * .2),
          s * (.03 + .045 * big),
          fill(i == 6 ? spec.accent : spec.ink, alpha),
        );
      }
    case ScrMotif.arc:
      circle(s * .08, s, s * .72, fill(spec.ink));
      circle(s * .08, s, s * .48, fill(spec.ground[1]));
      circle(s * .08, s, s * .26, fill(spec.accent));
      circle(s * .76, s * .24, s * .055, fill(spec.accent, .9));
    case ScrMotif.steps:
      for (var i = 0; i < 5; i++) {
        final alpha = i == 4 ? 1.0 : .5 + i * .12;
        final rect = Rect.fromLTWH(
          0,
          s * (.24 + i * .14),
          s * (.3 + i * .14),
          s * .11,
        );
        canvas.drawRect(rect, fill(i == 4 ? spec.accent : spec.ink, alpha));
      }
  }
  canvas.drawRect(
    box,
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(s, s),
        [
          const Color(0x33FFFFFF),
          const Color(0x00FFFFFF),
          const Color(0x29000000),
        ],
        [0, .45, 1],
      ),
  );
  return recorder.endRecording();
}
