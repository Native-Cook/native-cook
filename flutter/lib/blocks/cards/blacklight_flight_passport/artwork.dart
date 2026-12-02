import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = BfpMotion;

/// Daylight and blacklight colours (Swift's `BlacklightFlightPassportTheme`).
class BfpPalette {
  const BfpPalette({
    required this.bg,
    required this.cover,
    required this.page,
    required this.page2,
    required this.map,
    required this.arc,
    required this.airport,
    required this.ink,
    required this.inkSoft,
    required this.text,
    required this.grey,
    required this.button,
    required this.buttonInk,
    required this.chrome,
    required this.chromeInk,
    required this.header,
    required this.headerSub,
    this.chromeAlpha = 1,
  });

  final int bg, cover, page, page2, map, arc, airport, ink, inkSoft, text, grey;
  final int button, buttonInk, chrome, chromeInk, header, headerSub;
  final double chromeAlpha;

  static const light = BfpPalette(
    bg: 0xF3F2EE,
    cover: 0x13245E,
    page: 0xEEF2EC,
    page2: 0xE6EEEA,
    map: 0xA6D2BA,
    arc: 0xB4642E,
    airport: 0xD8433A,
    ink: 0x1C2C6E,
    inkSoft: 0x2F43A0,
    text: 0x202226,
    grey: 0x6B6F7A,
    button: 0xFFFFFF,
    buttonInk: 0x16171A,
    chrome: 0xFFFFFF,
    chromeInk: 0x16171A,
    header: 0x16171A,
    headerSub: 0x7A7D86,
  );

  static const uv = BfpPalette(
    bg: 0x090A2A,
    cover: 0x1A1460,
    page: 0xB9B9F6,
    page2: 0xE6C8F6,
    map: 0xF27FE6,
    arc: 0x3F2AA3,
    airport: 0x7A3CF0,
    ink: 0x1D2470,
    inkSoft: 0x3A3FB0,
    text: 0x20214A,
    grey: 0x4E4F8A,
    button: 0x3B1F98,
    buttonInk: 0xFFFFFF,
    chrome: 0xFFFFFF,
    chromeAlpha: .12,
    chromeInk: 0xFFFFFF,
    header: 0xFFFFFF,
    headerSub: 0xB9B8E8,
  );

  static const bgGlow = 0x3A23B8, glowLine = 0x5FF3FF, stamp = 0xFF7AD9;
}

const _airports = <String, (double, double)>{
  'SFO': (-122.4, 37.6),
  'LAX': (-118.4, 33.9),
  'SEA': (-122.3, 47.4),
  'JFK': (-73.8, 40.6),
  'MEX': (-99.1, 19.4),
  'GRU': (-46.5, -23.4),
  'HNL': (-157.9, 21.3),
  'LHR': (-0.45, 51.5),
  'CDG': (2.5, 49.0),
  'FCO': (12.2, 41.8),
  'IST': (28.8, 41.3),
  'DXB': (55.4, 25.2),
  'DEL': (77.1, 28.6),
  'BKK': (100.7, 13.7),
  'SIN': (103.9, 1.3),
  'HKG': (113.9, 22.3),
  'ICN': (126.4, 37.5),
  'NRT': (140.4, 35.8),
  'SYD': (151.2, -33.9),
  'JNB': (28.2, -26.1),
  'KEF': (-22.6, 64.0),
};

const _routes = <(String, String, double)>[
  ('SFO', 'NRT', .22),
  ('SFO', 'ICN', .2),
  ('SFO', 'JFK', .18),
  ('JFK', 'LHR', .22),
  ('LHR', 'CDG', .4),
  ('CDG', 'FCO', .3),
  ('FCO', 'IST', .3),
  ('IST', 'DXB', .25),
  ('DXB', 'DEL', .25),
  ('DEL', 'BKK', .25),
  ('BKK', 'SIN', .3),
  ('SIN', 'SYD', .22),
  ('HKG', 'NRT', .3),
  ('SFO', 'HNL', .2),
  ('LAX', 'MEX', .25),
  ('MEX', 'GRU', .22),
  ('JFK', 'KEF', .25),
  ('DXB', 'JNB', .18),
];

/// Simplified round flags: stripes across ('h'), down ('v'), or a disc on a field ('dot').
const _flags = <(String, List<int>)>[
  ('h', [0xB22234, 0xFFFFFF, 0xB22234, 0x3C3B6E]),
  ('v', [0x009246, 0xFFFFFF, 0xCE2B37]),
  ('dot', [0xFFFFFF, 0xBC002D]),
  ('dot', [0xFFFFFF, 0xC60C30]),
  ('h', [0x000000, 0xDD0000, 0xFFCE00]),
  ('v', [0x002395, 0xFFFFFF, 0xED2939]),
  ('h', [0x00732F, 0xFFFFFF, 0x000000]),
  ('v', [0x006847, 0xFFFFFF, 0xCE1126]),
  ('dot', [0x009C3B, 0xFFDF00]),
  ('h', [0xED1C24, 0xFFFFFF, 0x241D4F, 0xFFFFFF, 0xED1C24]),
  ('dot', [0xE30A17, 0xFFFFFF]),
  ('h', [0x012169, 0xC8102E, 0x012169]),
  ('dot', [0x00247D, 0xFFFFFF]),
];

Offset _project(String code) {
  final p = _airports[code]!;
  return Offset((p.$1 + 170) / 360 * 341, 34 + (78 - p.$2) * 1.42);
}

/// A route: a quadratic arc from [a] to [b] bowed through [c], with a table from length to
/// parameter so it can be trimmed by length like SwiftUI's `trimmedPath`.
class _Arc {
  _Arc(this.a, this.b, this.c) {
    var length = 0.0;
    var previous = a;
    lengths[0] = 0;
    for (var i = 1; i <= _samples; i++) {
      final p = at(i / _samples);
      length += (p - previous).distance;
      lengths[i] = length;
      previous = p;
    }
    path
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
  }

  static const _samples = 64;
  final Offset a, b, c;
  final lengths = Float64List(_samples + 1);
  final path = Path();

  Offset at(double u) {
    final q = 1 - u;
    return a * (q * q) + c * (2 * q * u) + b * (u * u);
  }

  /// The parameter at [fraction] of the arc's length.
  double paramAt(double fraction) {
    final target = fraction * lengths[_samples];
    var i = 1;
    while (i < _samples && lengths[i] < target) {
      i++;
    }
    final l0 = lengths[i - 1], l1 = lengths[i];
    final f = l1 > l0 ? (target - l0) / (l1 - l0) : 0.0;
    return (i - 1 + f) / _samples;
  }
}

/// The artwork's static geometry and the decoded map, loaded once.
abstract final class BfpArt {
  static const width = 402.0, height = 874.0;
  static ui.Image? map;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
    final buffer = await ui.ImmutableBuffer.fromAsset(
      'lib/blocks/cards/blacklight_flight_passport/assets/map-dots.webp',
    );
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    map = (await codec.getNextFrame()).image;
    codec.dispose();
  }();

  static final arcs = [
    for (final (from, to, bow) in _routes)
      () {
        final a = _project(from), b = _project(to);
        final c = Offset(
          (a.dx + b.dx) / 2,
          (a.dy + b.dy) / 2 - (b - a).distance * bow,
        );
        return _Arc(a, b, c);
      }(),
  ];

  static final plane = () {
    final p = Path()
      ..moveTo(0, -9)
      ..cubicTo(.9, -9, 1.4, -7.8, 1.4, -6.4);
    for (final (x, y) in const [
      (1.4, -2.2),
      (8.6, 2.2),
      (8.6, 4.0),
      (1.4, 1.9),
      (1.4, 6.0),
      (3.6, 7.8),
      (3.6, 9.0),
      (0.0, 8.0),
      (-3.6, 9.0),
      (-3.6, 7.8),
      (-1.4, 6.0),
      (-1.4, 1.9),
      (-8.6, 4.0),
      (-8.6, 2.2),
      (-1.4, -2.2),
      (-1.4, -6.4),
    ]) {
      p.lineTo(x, y);
    }
    return p
      ..cubicTo(-1.4, -7.8, -.9, -9, 0, -9)
      ..close();
  }();

  static final guilloche = () {
    final p = Path();
    for (var i = 0; i < 22; i++) {
      final y = 20 + i * 19.0;
      p.moveTo(0, y);
      for (var x = 0.0; x <= 341; x += 4) {
        p.lineTo(
          x,
          y + 5 * math.sin(x / 17 + i * .7) + 3 * math.sin(x / 7.3 - i),
        );
      }
    }
    return p;
  }();

  static final rosette = () {
    final p = Path();
    for (var k = 0; k <= 720; k++) {
      final theta = k / 720 * math.pi * 2 * 13;
      final x = 21 * math.cos(theta) + 22 * math.cos(21 / 13 * theta);
      final y = 21 * math.sin(theta) - 22 * math.sin(21 / 13 * theta);
      if (k == 0) {
        p.moveTo(x, y);
      } else {
        p.lineTo(x, y);
      }
    }
    return p;
  }();
}

final _fill = Paint();
final _line = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _blurred = Paint();
final _trim = Path();
final _layer = Paint();
final _mask = Paint()..blendMode = BlendMode.dstIn;

final _mapPaints = <int, Paint>{};
final _pageShaders = <int, Shader>{};
final _reachShaders = <int, Shader>{};
final _torchShader = ui.Gradient.radial(
  Offset.zero,
  1,
  const [Color(0xFF000000), Color(0xE6000000), Color(0x00000000)],
  const [0, .55, 1],
);
final _sheenShader = ui.Gradient.linear(
  const Offset(-90, 188),
  const Offset(90, 188 + 452 * .5),
  [
    rgb(0xFFFFFF, 0),
    rgb(0xC9F2FF, .1),
    rgb(0xFFE7FB, .16),
    rgb(0xE9FFD9, .1),
    rgb(0xFFFFFF, 0),
  ],
  const [0, .35, .5, .65, 1],
);
final _uvBackdrop = ui.Gradient.linear(
  Offset.zero,
  const Offset(0, 874),
  [rgb(0x141052), rgb(BfpPalette.uv.bg), rgb(0x05061A)],
  const [0, .45, 1],
);
final _uvGlow = ui.Gradient.radial(const Offset(201, -20), 260, [
  rgb(BfpPalette.bgGlow, .85),
  rgb(BfpPalette.bgGlow, 0),
]);

TextStyle _face(String face, double size, Color color) => TextStyle(
  fontFamily: 'BlacklightFlightPassport$face',
  fontSize: size,
  color: color,
);

/// Swift's `text(_:x:cy:size:face:color:anchor:)`: the first baseline at `cy + size * 0.36`.
void _text(
  Canvas c,
  String value,
  double x,
  double cy,
  double size,
  String face,
  Color color, [
  double anchor = 0,
]) => paintBaseline(
  c,
  textPainter(value, _face(face, size, color)),
  x,
  cy + size * .36,
  anchor: anchor,
);

/// A counter drawn a character at a time, so rolling numbers lay out nothing new per frame.
void _counter(
  Canvas c,
  String value,
  double x,
  double cy,
  double size,
  String face,
  Color color,
) {
  final style = _face(face, size, color);
  var left = x;
  for (var i = 0; i < value.length; i++) {
    final p = textPainter(value[i], style);
    paintBaseline(c, p, left, cy + size * .36);
    left += p.width;
  }
}

String _grouped(int n) {
  final digits = n.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    out.write(digits[i]);
    final remaining = digits.length - 1 - i;
    if (remaining > 0 && remaining % 3 == 0) out.write(',');
  }
  return out.toString();
}

void _segment(
  Canvas c,
  double x,
  double y,
  double x2,
  double y2,
  Color color,
  double width,
) {
  _line
    ..color = color
    ..strokeWidth = width;
  c.drawLine(Offset(x, y), Offset(x2, y2), _line);
}

void _plane(
  Canvas c,
  double x,
  double y,
  double degrees,
  double scale,
  Color color,
) {
  _fill.color = color;
  c
    ..save()
    ..translate(x, y)
    ..rotate(degrees * math.pi / 180)
    ..scale(scale)
    ..drawPath(BfpArt.plane, _fill)
    ..restore();
}

void _flag(Canvas c, double x, double y, int index) {
  final (kind, colors) = _flags[index];
  const r = 5.4;
  c
    ..save()
    ..clipRRect(
      RRect.fromRectXY(Rect.fromCircle(center: Offset(x, y), radius: r), r, r),
    );
  if (kind == 'dot') {
    _fill.color = rgb(colors[0]);
    c.drawCircle(Offset(x, y), r, _fill);
    _fill.color = rgb(colors[1]);
    c.drawCircle(Offset(x, y), r * .45, _fill);
  } else {
    final step = 10.8 / colors.length;
    for (var i = 0; i < colors.length; i++) {
      _fill.color = rgb(colors[i]);
      c.drawRect(
        kind == 'h'
            ? Rect.fromLTWH(x - r, y - r + step * i, 10.8, step + .2)
            : Rect.fromLTWH(x - r + step * i, y - r, step + .2, 10.8),
        _fill,
      );
    }
  }
  c.restore();
  _line
    ..color = const Color(0x26000000)
    ..strokeWidth = .6;
  c.drawCircle(Offset(x, y), r, _line);
}

double _pop(double u) =>
    u <= 0 ? 0 : (u >= 1 ? 1 : 1 + .6 * math.sin(math.pi * u) * (1 - u));

/// The passport page in its own 341-wide space (Swift's `page`).
void _page(Canvas c, BfpFrame f, bool uv, BfpDriver live) {
  final p = uv ? BfpPalette.uv : BfpPalette.light;
  for (var i = 0; i < 11; i++) {
    final x = 14 + i * 31.0;
    if (i == 2 || i == 9) {
      _text(c, 'SFO', x - 6, 26, 7, 'InterSemiBold', rgb(p.ink, .28));
    } else {
      _plane(c, x, 26, 90, .42, rgb(p.ink, .28));
    }
  }
  final map = BfpArt.map;
  if (map != null) {
    final paint = _mapPaints[p.map] ??= Paint()
      ..colorFilter = ColorFilter.mode(rgb(p.map), BlendMode.srcIn)
      ..filterQuality = FilterQuality.medium;
    c.drawImageRect(
      map,
      Rect.fromLTWH(0, 0, map.width.toDouble(), map.height.toDouble()),
      const Rect.fromLTWH(0, 34, 341, 176),
      paint,
    );
  }
  if (uv) {
    _line
      ..color = rgb(BfpPalette.glowLine, .42 * (.4 + .6 * f.glow))
      ..strokeWidth = .7;
    c.drawPath(BfpArt.guilloche, _line);
    _line
      ..color = rgb(BfpPalette.stamp, .55 * f.glow)
      ..strokeWidth = .7;
    c
      ..save()
      ..translate(341 - 64, 318)
      ..rotate(2 * math.pi * live.amb / _M.loop / 6)
      ..drawPath(BfpArt.rosette, _line)
      ..restore();
    _blurred
      ..color = rgb(BfpPalette.glowLine, .34 * f.glow)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .6 / 4.6);
    c
      ..save()
      ..translate(341 * .74, 296)
      ..rotate(-24 * math.pi / 180)
      ..scale(4.6)
      ..drawPath(BfpArt.plane, _blurred)
      ..restore();
  }
  for (var i = 0; i < BfpArt.arcs.length; i++) {
    final progress = f.routes[i];
    if (progress <= .001) continue;
    final arc = BfpArt.arcs[i];
    _line
      ..color = rgb(p.arc, f.fade)
      ..strokeWidth = uv ? 1.5 : 1.25;
    if (progress < .999) {
      // De Casteljau: the arc from 0 to the parameter at this fraction of its length.
      final u = arc.paramAt(progress);
      final c1 = arc.a + (arc.c - arc.a) * u;
      final end = arc.at(u);
      _trim
        ..reset()
        ..moveTo(arc.a.dx, arc.a.dy)
        ..quadraticBezierTo(c1.dx, c1.dy, end.dx, end.dy);
      c.drawPath(_trim, _line);
      // The plane rides the curve's parameter, as in Swift.
      final q = 1 - progress;
      final at = arc.at(progress);
      final dx =
          2 * q * (arc.c.dx - arc.a.dx) + 2 * progress * (arc.b.dx - arc.c.dx);
      final dy =
          2 * q * (arc.c.dy - arc.a.dy) + 2 * progress * (arc.b.dy - arc.c.dy);
      _plane(
        c,
        at.dx,
        at.dy,
        math.atan2(dy, dx) * 180 / math.pi + 90,
        .62,
        uv ? const Color(0xFFFFFFFF) : rgb(p.ink),
      );
    } else {
      c.drawPath(arc.path, _line);
    }
  }
  // Dots follow all routes, so crossings never paint over airport markers.
  _fill.color = rgb(p.airport, f.fade);
  for (var i = 0; i < BfpArt.arcs.length; i++) {
    final progress = f.routes[i];
    if (progress <= .001) continue;
    final arc = BfpArt.arcs[i];
    c.drawCircle(arc.a, 2.1 * _pop(math.min(1, progress * 6)), _fill);
    if (progress > .92) {
      c.drawCircle(arc.b, 2.1 * _pop((progress - .92) / .08), _fill);
    }
  }
  for (var k = 0; k < 13; k++) {
    _flag(c, 341 / 2 - 6 * 11.6 + k * 11.6, 214, k);
  }
  _segment(c, 0, 228, 341, 228, rgb(p.ink, .15), .8);
  _text(c, 'MY CONTRAIL PASSPORT', 13, 248, 14.5, 'InterSemiBold', rgb(p.ink));
  _fill.color = rgb(p.ink, .75);
  c.drawRect(const Rect.fromLTWH(14, 260, 9, 6), _fill);
  _text(
    c,
    'PASSPORT • PASS • PASAPORTE',
    26,
    263,
    6.8,
    'InterSemiBold',
    rgb(p.ink),
  );
  _fill.color = rgb(0xFFFFFF, uv ? .5 : 1);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(316, 237, 22, 22),
      const Radius.circular(5),
    ),
    _fill,
  );
  _plane(c, 327, 248, 45, .8, uv ? rgb(p.ink) : rgb(0xC9A8F2));
  final k = f.count;
  _counter(c, '${(27 * k).round()}', 13, 299, 34, 'InterSemiBold', rgb(p.text));
  _text(c, 'flights', 13, 333, 27, 'InterRegular', rgb(p.inkSoft));
  const rows = [
    ('Authority', 'Contrail'),
    ('Place of issue', 'SFO'),
    ('Date of issue', '28 JUN 26'),
    ('Member since', '26 JUN 26'),
  ];
  const rowY = <double>[291, 308, 325, 342];
  for (var i = 0; i < 4; i++) {
    final label = _face('InterMedium', 10.5, rgb(p.inkSoft));
    _text(c, rows[i].$1, 124, rowY[i], 10.5, 'InterMedium', rgb(p.inkSoft));
    final w = textPainter('${rows[i].$1} ', label).width;
    _text(c, rows[i].$2, 124 + w, rowY[i], 10.5, 'InterRegular', rgb(p.grey));
  }
  const labels = ['Distance', 'Flight Time', 'Airports', 'Airlines'];
  const xs = <double>[13, 140, 225, 300];
  for (var i = 0; i < 4; i++) {
    _text(c, labels[i], xs[i], 367, 10.5, 'InterRegular', rgb(p.grey));
    final value = switch (i) {
      0 => '${_grouped((128714 * k).round())} km',
      1 => '${(7 * k).round()}d ${k.round()}h',
      2 => '${(21 * k).round()}',
      _ => '${(14 * k).round()}',
    };
    _counter(c, value, xs[i], 384, 18, 'InterMedium', rgb(p.text));
  }
  const mrz = [
    'ALLTIME<<SAM<<RIVERA<<MEMBER26JUN26<<@CONTRAIL<<<<',
    'ISSUED28JUN26SFO<<<<<<<<<<<<<<<<<<<<<<CONTRAIL.APP',
  ];
  for (var i = 0; i < 2; i++) {
    _text(
      c,
      mrz[i],
      13,
      i == 0 ? 414 : 426,
      10.3,
      'JetBrainsMonoRegular',
      rgb(p.ink, .85),
    );
  }
  if (uv && f.glow > .001) {
    c
      ..save()
      ..translate(237, 402)
      ..rotate(-8 * math.pi / 180);
    _line
      ..color = rgb(BfpPalette.stamp, .75 * f.glow)
      ..strokeWidth = 1.6;
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-70, -13, 140, 26),
        const Radius.circular(6),
      ),
      _line,
    );
    paintGroup(c, const Rect.fromLTWH(-80, -15, 160, 30), .85 * f.glow, () {
      _text(
        c,
        'VERIFIED TRAVELLER · 2026',
        0,
        0,
        11,
        'InterBold',
        rgb(BfpPalette.stamp),
        .5,
      );
    });
    c.restore();
  }
}

/// The whole screen in one look (Swift's `world`), in the 402 × 874 design space.
void _world(
  Canvas c,
  BfpFrame f,
  bool uv,
  BfpDriver live,
  double dy,
  double scale,
) {
  final p = uv ? BfpPalette.uv : BfpPalette.light;
  final backdrop = Rect.fromLTWH(
    0,
    -dy / scale - 40,
    402,
    1000 + 2 * dy / scale,
  );
  if (uv) {
    _fill.shader = _uvBackdrop;
    c.drawRect(backdrop, _fill);
    _fill.shader = _uvGlow;
    c.drawCircle(const Offset(201, -20), 260, _fill);
    _fill.shader = null;
  } else {
    _fill.color = rgb(p.bg);
    c.drawRect(backdrop, _fill);
  }
  for (final x in const <double>[40, 362]) {
    if (!uv) {
      _blurred
        ..color = const Color(0x12000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
      c.drawCircle(Offset(x, 91), 23, _blurred);
    }
    _fill.color = rgb(p.chrome, p.chromeAlpha);
    c.drawCircle(Offset(x, 89), 23, _fill);
  }
  final ink = rgb(p.chromeInk);
  _segment(c, 33, 82, 47, 96, ink, 2);
  _segment(c, 47, 82, 33, 96, ink, 2);
  _line
    ..color = ink
    ..strokeWidth = 1.6;
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(352, 81, 20, 16),
      const Radius.circular(3),
    ),
    _line,
  );
  _segment(c, 352, 86, 372, 86, ink, 1.6);
  _segment(c, 364, 86, 364, 97, ink, 1.6);
  _text(
    c,
    'Your All-Time Passport',
    201,
    81,
    17,
    'InterMedium',
    rgb(p.header),
    .5,
  );
  _text(c, 'View and Share', 201, 99, 14, 'InterRegular', rgb(p.headerSub), .5);

  if (uv) {
    _blurred
      ..color = rgb(0x7B6CFF, .35 * (.5 + .5 * f.glow))
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(31, 188, 341, 452),
        const Radius.circular(14),
      ),
      _blurred,
    );
  } else {
    _blurred
      ..color = const Color.fromRGBO(13, 20, 51, .16)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);
    c.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(37, 202, 329, 452),
        const Radius.circular(14),
      ),
      _blurred,
    );
  }
  _fill.color = rgb(p.cover);
  c.drawRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(31, 188, 341, 452),
      const Radius.circular(14),
    ),
    _fill,
  );
  final pageRect = RRect.fromRectAndRadius(
    const Rect.fromLTWH(31, 198, 341, 430),
    const Radius.circular(4),
  );
  _fill.shader = _pageShaders[p.page] ??= ui.Gradient.linear(
    const Offset(31, 188),
    const Offset(372, 640),
    [rgb(p.page), rgb(p.page2)],
  );
  c.drawRRect(pageRect, _fill);
  _fill.shader = null;
  c
    ..save()
    ..clipRRect(pageRect)
    ..translate(31, 188);
  _page(c, f, uv, live);
  c.restore();

  // The Blacklight button.
  c
    ..save()
    ..translate(200, 681.5);
  final pressScale = 1 - .04 * math.max(f.press, live.pressP);
  c.scale(pressScale);
  final button = RRect.fromRectAndRadius(
    const Rect.fromLTWH(-51, -15.5, 102, 31),
    const Radius.circular(15.5),
  );
  if (uv) {
    _blurred
      ..color = rgb(
        0xB38CFF,
        .55 + .25 * math.sin(2 * math.pi * 2 * live.amb / _M.loop),
      )
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
    c.drawRRect(button, _blurred);
  }
  _fill.color = rgb(p.button);
  c.drawRRect(button, _fill);
  _line
    ..color = uv ? rgb(0xD9C2FF) : const Color(0x1A000000)
    ..strokeWidth = uv ? 1.6 : 1;
  c.drawRRect(button, _line);
  _fill.color = rgb(p.buttonInk);
  c
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-35, -6.5, 5, 13),
        const Radius.circular(1.5),
      ),
      _fill,
    )
    ..drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-36.4, -8, 7.8, 4),
        const Radius.circular(1),
      ),
      _fill,
    );
  _text(c, 'Blacklight', -21, 0, 15, 'InterMedium', rgb(p.buttonInk));
  c.restore();

  // The share row.
  const shareX = <double>[86, 201, 315];
  const shareLabels = ['Messages', 'Photos', 'More'];
  final shareInk = uv ? const Color(0xFFFFFFFF) : rgb(0x111111);
  final inner = uv ? rgb(0x141052) : const Color(0xFFFFFFFF);
  for (var i = 0; i < 3; i++) {
    final x = shareX[i];
    _fill.color = shareInk;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 13, 783, 26, 26),
        const Radius.circular(7),
      ),
      _fill,
    );
    _fill.color = inner;
    if (i == 0) {
      c
        ..drawOval(Rect.fromLTWH(x - 8, 789.5, 16, 12), _fill)
        ..drawCircle(Offset(x - 5, 802), 2, _fill);
    } else if (i == 1) {
      _line
        ..color = inner
        ..strokeWidth = 1.1;
      for (var k = 0; k < 8; k++) {
        final a = k / 8 * math.pi * 2;
        c.drawCircle(
          Offset(x + math.cos(a) * 3.6, 796 + math.sin(a) * 3.6),
          3.6,
          _line,
        );
      }
    } else {
      for (var k = -1; k <= 1; k++) {
        c.drawCircle(Offset(x + k * 5.5, 796), 1.9, _fill);
      }
    }
    _text(c, shareLabels[i], x, 820, 15, 'InterRegular', shareInk, .5);
  }
}

final _inkFrame = BfpFrame();

/// One frame of the screen (Swift's `scene`): daylight, the hologram sheen, and the blacklight
/// world under its spreading light and the finger's torch.
void paintBfpScene(Canvas canvas, Size size, BfpFrame f, BfpDriver live) {
  final scale = size.width / BfpArt.width;
  final dy = (size.height - BfpArt.height * scale) / 2;
  final c = canvas
    ..save()
    ..translate(0, dy)
    ..scale(scale);
  _world(c, f, false, live, dy, scale);

  final sheenA = 1 - _M.smooth(f.uv * 3);
  if (sheenA > .01) {
    const card = Rect.fromLTWH(31, 188, 341, 452);
    final u = .5 + .18 * math.sin(2 * math.pi * live.amb / _M.loop);
    final cx = card.left + card.width * u;
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(card, const Radius.circular(14)))
      ..translate(cx, 0);
    _fill
      ..shader = _sheenShader
      ..color = Color.fromRGBO(0, 0, 0, sheenA)
      ..blendMode = BlendMode.plus;
    c.drawRect(card.shift(Offset(-cx, 0)), _fill);
    _fill
      ..shader = null
      ..blendMode = BlendMode.srcOver;
    c.restore();
  }

  final reach = f.uv, torch = live.torch;
  if (reach > .001 || torch > .01) {
    final bounds = Rect.fromLTWH(
      0,
      -dy / scale - 40,
      402,
      1000 + 2 * dy / scale,
    );
    c.saveLayer(bounds, _layer);
    _inkFrame
      ..t = f.t
      ..fade = f.fade
      ..count = f.count
      ..press = f.press
      ..uv = f.uv
      ..glow = math.max(f.glow, torch);
    _inkFrame.routes.setAll(0, f.routes);
    _world(c, _inkFrame, true, live, dy, scale);
    c.saveLayer(bounds, _mask);
    if (reach > .001) {
      final radius = 20 + reach * 1080;
      _fill.shader = _reachShaders[radius.round()] ??= ui.Gradient.radial(
        const Offset(200, 681.5),
        radius.roundToDouble(),
        const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
        [
          0,
          math.max(0, (radius.roundToDouble() - 70) / radius.roundToDouble()),
          1,
        ],
      );
      c.drawCircle(const Offset(200, 681.5), radius, _fill);
    }
    if (torch > .01) {
      final radius = 84 * _M.smooth(torch);
      _fill.shader = _torchShader;
      c
        ..save()
        ..translate(live.tx, live.ty)
        ..scale(radius)
        ..drawCircle(Offset.zero, 1, _fill)
        ..restore();
    }
    _fill.shader = null;
    c
      ..restore()
      ..restore();
    final edge = 20 + reach * 1080 - 40;
    if (reach > .001 && reach < .999 && edge > 0) {
      _blurred
        ..color = rgb(0x8E6BFF, .35 * math.sin(math.pi * reach))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 26
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18);
      c.drawCircle(const Offset(200, 681.5), edge, _blurred);
      _blurred.style = PaintingStyle.fill;
    }
  }
  c.restore();
}
