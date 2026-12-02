import 'dart:ui';

import '../../../shared/paint_kit.dart';

/// One word of a type sheet: text, left edge (ref px) and tracking (pt at 402 pt wide).
typedef PpiWord = ({String text, double x, double tracking});

/// One line of a type sheet: baseline (ref px) and its words.
typedef PpiTextLine = ({double baseline, List<PpiWord> words});

/// A line of the sample note: the place sits between a prefix and a suffix.
typedef PpiNoteLine = ({
  String prefix,
  String place,
  String suffix,
  bool isCity,
});

/// A rect in reference pixels (the 1206 px wide recording).
typedef PpiRect = ({double x, double y, double width, double height});

/// Every number of `PastePlacesImportTheme.swift`, value for value. Positions are reference pixels of
/// a 1206 × 2622 recording; `PpiLayout.px`/`y` turn them into points.
abstract final class PpiTheme {
  static const referenceWidth = 1206.0;
  static const referencePoints = 402.0;
  static const referenceInset = 186.0;
  static const anybodyAscent = .795;
  static const anybodyDescent = .24;
  static const systemAscent = .953;
  static const systemDescent = .241;

  static const textFont = 'PastePlacesImportAnybodyText';
  static const extraFont = 'PastePlacesImportAnybodyExtraBold';

  static final ink = rgb(0x000000);
  static final white = rgb(0xffffff);
  static final hint = rgb(0x505050);
  static final counter = rgb(0x5e5e5e);
  static final placeholder = rgb(0xc2c2c6);
  static final glyph = rgb(0x444444);
  static final cardBorder = rgb(0xb8b8b8);
  static final buttonFill = const Color.fromRGBO(49, 49, 50, .38);
  static final background = rgb(0xededed);

  static const pageStops = <(double, int)>[
    (0, 0xf7f7f7),
    (100, 0xf5f5f5),
    (200, 0xf1f1f1),
    (300, 0xececec),
    (500, 0xececeb),
    (800, 0xebebeb),
    (1100, 0xededed),
    (1400, 0xededed),
    (1600, 0xebebeb),
    (2000, 0xebebeb),
    (2300, 0xe9eae9),
    (2622, 0xe8e9e8),
  ];

  static const glowBand = (
    centerX: 603.0,
    centerY: 2270.0,
    radiusX: 960.0,
    radiusY: 340.0,
    color: 0xd9e5ee,
    opacity: .8,
  );
  static const glowCorner = (
    centerX: 0.0,
    centerY: 2650.0,
    radiusX: 600.0,
    radiusY: 440.0,
    color: 0xd3e0e9,
    opacity: .95,
  );

  static const cardRadius = 101.0;
  static const hairline = 2.0;
  static const PpiRect card = (x: 98, y: 1271, width: 1010, height: 868);
  static const PpiRect button = (x: 90, y: 2337, width: 1026, height: 189);
  static const close = (
    x1: 1080.0,
    y1: 206.0,
    x2: 1116.0,
    y2: 243.0,
    stroke: 6.0,
  );
  static const PpiRect clipboard = (
    x: 508,
    y: 2010.5,
    width: 33.5,
    height: 41.5,
  );

  static const headingSize = 25.1;
  static const List<PpiTextLine> headingLines = [
    (
      baseline: 811.1,
      words: [
        (text: 'import', x: 175.1, tracking: .77),
        (text: 'places', x: 498.0, tracking: .5),
        (text: 'from', x: 802.1, tracking: .86),
      ],
    ),
    (
      baseline: 915.4,
      words: [
        (text: 'notes', x: 293.0, tracking: .42),
        (text: 'or', x: 561.1, tracking: .42),
        (text: 'texts', x: 676.2, tracking: 0),
      ],
    ),
  ];

  static const hintSize = 12.6;
  static const List<PpiTextLine> hintLines = [
    (
      baseline: 1039.6,
      words: [
        (text: 'works', x: 194.8, tracking: -.04),
        (text: 'best', x: 331.1, tracking: -.79),
        (text: 'when', x: 426.8, tracking: .21),
        (text: 'the', x: 546.5, tracking: -.95),
        (text: 'places', x: 620.1, tracking: -.05),
        (text: 'in', x: 760.5, tracking: -.12),
        (text: 'the', x: 807.5, tracking: -1.12),
        (text: 'list', x: 880.5, tracking: -.45),
        (text: 'are', x: 950.6, tracking: -.45),
        (text: 'all', x: 1029.6, tracking: .55),
      ],
    ),
    (
      baseline: 1089.1,
      words: [
        (text: 'from', x: 383.4, tracking: -1.06),
        (text: 'the', x: 489.5, tracking: -.84),
        (text: 'same', x: 562.5, tracking: .05),
        (text: 'region.', x: 681.1, tracking: .22),
      ],
    ),
  ];

  static const tipBaseline = 1189.3;
  static const List<PpiWord> tipWords = [
    (text: 'tip', x: 338.5, tracking: -.73),
    (text: 'include', x: 446.5, tracking: .27),
    (text: 'the', x: 602.5, tracking: -1.07),
    (text: 'city', x: 676.0, tracking: -.34),
    (text: 'name', x: 758.1, tracking: .1),
  ];
  static const PpiRect tipDash = (x: 398.5, y: 1176.7, width: 38, height: 3.9);
  static const PpiRect tipUnderline = (
    x: 446.5,
    y: 1199,
    width: 420,
    height: 4,
  );

  static const placeholderSize = 14.5;
  static const placeholderBaseline = 1412.0;
  static const List<PpiWord> placeholderWords = [
    (text: 'paste', x: 184.8, tracking: -.63),
    (text: 'your', x: 322.3, tracking: -.08),
    (text: 'note', x: 440.8, tracking: -.74),
    (text: 'or', x: 553.6, tracking: -1.3),
    (text: 'text', x: 616.4, tracking: -1.52),
    (text: 'here...', x: 715.8, tracking: .14),
  ];

  static const counterSize = 15.3;
  static const counterBaseline = 2220.5;
  static const List<PpiWord> counterWords = [
    (text: '0/10,000', x: 100.4, tracking: 1.38),
    (text: 'characters', x: 329.8, tracking: -1.07),
  ];

  static const paste = (
    size: 16.6,
    tracking: -.75,
    text: 'paste',
    baseline: 2047.5,
    left: 571.0,
  );
  static const start = (
    size: 16.6,
    tracking: -.08,
    text: 'start import',
    baseline: 2448.9,
  );
  static const pin = (size: 14.6, text: '📍', left: 128.0, top: 998.8);

  static final noteInk = rgb(0x262626);
  static const marker = Color.fromRGBO(255, 213, 46, .5);
  static final detect = rgb(0x3b78e7);
  static final buttonSolid = rgb(0x1c1c1e);

  static const List<PpiNoteLine> noteLines = [
    (prefix: 'weekend in ', place: 'velmora', suffix: '', isCity: true),
    (prefix: 'brunch at ', place: 'oriel café', suffix: '', isCity: false),
    (prefix: 'sunset at ', place: 'alto point', suffix: '', isCity: false),
    (prefix: '', place: 'tide market', suffix: ', sat only', isCity: false),
    (prefix: 'dinner at ', place: 'fennel & fig', suffix: '', isCity: false),
    (prefix: 'drinks at ', place: 'lantern bar', suffix: '', isCity: false),
  ];
  static final noteText = noteLines
      .map((l) => l.prefix + l.place + l.suffix)
      .join('\n');

  // Note.
  static const noteSize = 14.5;
  static const noteLeft = 184.8;
  static const noteFirstBaseline = 1412.0;
  static const notePitch = 66.0;
  static const scanTop = 1355.0;
  static const scanBottom = 1790.0;
  static const scanTrail = 90.0;
  static const scanStroke = 4.0;
  static const markerTop = .42;
  static const markerBottom = .9;
  static const markerOver = 6.0;
  static const markerRadius = 6.0;
  static const underlineGap = 7.0;
  static const underlineStroke = 4.0;

  // Chips.
  static const chipHeight = 72.0;
  static const chipRadius = 36.0;
  static const chipPadLeft = 24.0;
  static const chipPadRight = 30.0;
  static const chipPinGap = 9.0;
  static const chipSize = 12.6;
  static const chipPinSize = 11.0; // pt
  static const chipMapScale = .8;

  // The editable text area, ref px.
  static const inputLeft = 184.8;
  static const inputRight = 98.0 + 1010.0 - 89.0;
  static const inputBottom = 1930.0;
  static const inputMax = 10000;
  static const inputLabel = 'Note to import';

  // Map colours.
  static final land = rgb(0xf3f0e9);
  static final park = rgb(0xdee9d4);
  static final water = rgb(0xd3e2ee);
  static final shore = rgb(0xc3d5e4);
  static final street = rgb(0xffffff);
  static final casing = rgb(0xe3ded4);
  static final minor = rgb(0xfbfaf6);
  static const creaseDark = Color.fromRGBO(0, 0, 0, .07);
  static const creaseLight = Color.fromRGBO(255, 255, 255, .85);
  static final route = rgb(0x3b78e7);
  static final routeCasing = rgb(0xffffff);
  static final dot = rgb(0x3b78e7);
  static final dotRing = rgb(0xffffff);

  // Map shape.
  static const sea =
      'M 430 0 C 470 80 560 120 640 130 C 700 138 760 118 792 150 C 818 176 782 214 802 246 C 832 292 920 322 1010 382 L 1010 0 Z';
  static const river =
      'M 990 370 C 860 420 760 400 660 470 C 560 540 430 500 300 560 C 200 605 90 580 -10 600';
  static const parks = <(double, double, double, double)>[
    (330, 340, 120, 62),
    (860, 720, 96, 58),
  ];
  static const major = [
    'M -10 250 C 220 230 420 310 620 300 C 780 292 900 470 1020 520',
    'M 230 -10 C 250 300 330 560 420 880',
    'M -10 770 C 300 700 620 800 1020 690',
    'M 600 120 C 610 400 680 640 760 880',
  ];
  static const minorAngle = -12.0;
  static const minorGap = 70.0;
  static const minorW = 6.0;
  static const majorW = 13.0;
  static const casingW = 18.0;
  static const riverW = 28.0;
  static const shoreW = 34.0;
  static const seaShoreW = 4.0;
  static const creaseW = 2.0;

  /// The five places on the map (dot centres, card-local ref px), in the note's order.
  static const spots = <(double, double)>[
    (165, 290),
    (770, 192),
    (640, 452),
    (150, 640),
    (560, 760),
  ];

  // Pins on the map, pt at 402 pt wide.
  static const pinDotR = 4.4;
  static const pinCoreR = 2.7;
  static const pinGap = 3.0;
  static const pinShadowRx = 9.0;
  static const pinShadowRy = 2.6;
  static const pinShadowBlur = 2.2;
  static const pinRoute = 2.4;
  static const pinRouteCasing = 4.6;

  static const foundPrefix = 'found ';
  static const foundSuffix = ' place';
  static const foundPlural = 's';
  static const textDigitAdvance = 1186.0 / 2000.0;
  static const extraDigitAdvance = 1309.0 / 2000.0;
  static const zeroAdvance = 1139.0 / 2000.0;

  /// Drawn back to front: document, chat, notes.
  static const icons = <(String, PpiRect)>[
    ('doc', (x: 665, y: 373, width: 142, height: 190)),
    ('chat', (x: 499, y: 418, width: 214, height: 213)),
    ('notes', (x: 383, y: 358, width: 213, height: 212)),
  ];
}
