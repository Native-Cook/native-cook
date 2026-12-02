import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import 'motion.dart';

typedef _M = FrostHeartRewardsMotion;

/// A box in the 402 × 874 design (measured on the 1206 × 2622 reference).
class FhrBox {
  const FhrBox(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
  double get cx => x + w / 2;
  double get cy => y + h / 2;
  Rect get rect => Rect.fromLTWH(x, y, w, h);
}

class FhrFont {
  const FhrFont(this.size, this.weight, this.tracking);
  final double size, tracking;

  /// 0 regular, 1 medium, 2 semibold, 3 bold.
  final int weight;
  FhrFont sized(double s) => FhrFont(s, weight, tracking);
}

class FhrPill {
  const FhrPill(
    this.text,
    this.x,
    this.y,
    this.w,
    this.h,
    this.r,
    this.baseline, [
    this.rotation = 0,
  ]);
  final String text;
  final double x, y, w, h, r, baseline, rotation;
}

class FhrChip {
  const FhrChip(this.value, this.body, this.baseline, this.font);
  final int value;
  final FhrBox body;
  final double baseline;
  final FhrFont font;
}

/// FrostHeartRewardsTheme: palette, type, the generated sprites' placement and the page layout.
abstract final class FhrTheme {
  static const background = 0xFF131313, panel = 0xFF1A1A1C, chip = 0xFF25242A;
  static const card = 0xFF25242A,
      text = 0xFFFFFEFF,
      body = 0xFFC0BFC5,
      timer = 0xFFB7B6BC;
  static const muted = 0xFF6A6A6A,
      pink = 0xFFF924EE,
      violet = 0xFFBE48F8,
      orange = 0xFFFC7B20;
  static const tab = 0xFF5B5962, activeTab = 0xFFC575F3, badgeRed = 0xFFFF0050;
  static const black = 0xFF131313, white = 0xFFFFFFFF;

  static const nav = FhrFont(18.3, 2, -.35);
  static const navBrand = FhrFont(15.4, 3, -.55);
  static const pill = FhrFont(13.3, 2, -.35);
  static const balance = FhrFont(47, 3, 1.5);
  static const nextTitle = FhrFont(12, 2, .05);
  static const remaining = FhrFont(20, 2, -.35);
  static const fraction = FhrFont(12.3, 2, 0);
  static const amount = FhrFont(19.3, 2, -.1);
  static const heading = FhrFont(15.3, 3, .15);
  static const filter = FhrFont(12, 3, .1);
  static const taskTitle = FhrFont(15.3, 3, -.1);
  static const taskBody = FhrFont(13.3, 0, .05);
  static const taskReward = FhrFont(12.7, 3, -.5);
  static const taskTimer = FhrFont(12.3, 3, .1);
  static const cartBadge = FhrFont(13, 0, -1);
  static const level = FhrFont(17.7, 2, -.3);

  // Sprites: x, y, w, h, rotation in degrees.
  static const bear = (63.5, 126.0, 230.0, 198.0, 2.0);
  static const heart = (58.0, 179.0, 251.0, 201.0, -.5);
  static const raisedPaw = (249.0, 174.0, 68.0, 83.0, 168.0);
  static const frontPaw = (54.5, 288.5, 90.0, 94.5, 0.0);
  static const slab = FhrBox(116, 250, 143, 82);
  static const slabRotation = -.36;

  /// Neutral-preserving hue rotation (Skia 4 × 5, offsets 0..1).
  static const amethyst = [
    .58,
    .42,
    0.0,
    0.0,
    0.0,
    -.16,
    1.12,
    .04,
    0.0,
    0.0,
    .75,
    -.25,
    .50,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
  ];
  static const bearMatrix = [
    .956408,
    0.0,
    0.0,
    0.0,
    .019412,
    0.0,
    1.032831,
    0.0,
    0.0,
    .024,
    0.0,
    0.0,
    1.030621,
    0.0,
    -.005808,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
  ];
  static const pawMatrix = [
    .570302,
    .130380,
    .057030,
    0.0,
    .073195,
    .012287,
    .323003,
    .008781,
    0.0,
    .079719,
    .087032,
    .052223,
    .635386,
    0.0,
    .045082,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
  ];
  static const identity = [
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
    0.0,
    0.0,
    0.0,
    0.0,
    1.0,
    0.0,
  ];

  /// a ∘ b for 4 × 5 colour matrices (b applied first).
  static List<double> compose(List<double> a, List<double> b) {
    final out = List<double>.filled(20, 0);
    for (var i = 0; i < 4; i++) {
      for (var j = 0; j < 5; j++) {
        var v = j == 4 ? a[i * 5 + 4] : 0.0;
        for (var k = 0; k < 4; k++) {
          v += a[i * 5 + k] * b[k * 5 + j];
        }
        out[i * 5 + j] = v;
      }
    }
    return out;
  }

  /// Flutter's matrix filter takes its offsets in 0..255, Skia's in 0..1.
  static ColorFilter colorFilter(List<double> m) => ColorFilter.matrix([
    for (var i = 0; i < 20; i++) i % 5 == 4 ? m[i] * 255 : m[i],
  ]);

  static const back = 'M29 79 L22 86 L29 93';
  static const chat =
      'M366 76 Q364 76 364 79 L364 90 Q364 92 367 92 L370 92 L370 97 L377 92 L383 92 Q386 92 386 89 L386 79 Q386 76 383 76 Z M369 81 L381 81 M369 85 L378 85';
  static const home =
      'M30 821 L30 818 L39 810 Q41 808 43 810 L49 815 M31 820 L31 830 Q31 832 34 832 L40 832 M46 819 A6 6 0 1 0 46 831 A6 6 0 1 0 46 819 M50 829 L54 833';
  static const list = 'M111 812 L130 812 M111 820 L130 820 M111 828 L130 828';
  static const wallet =
      'M192 814 L198 809 L210 813 M192 813 L211 813 Q213 813 213 815 L213 829 Q213 831 211 831 L193 831 Q191 831 191 829 L191 816 Q191 813 194 813 M207 821 L213 821';
  static const cart =
      'M272 808 L276 822 L293 817 L289 811 L275 811 M278 827 A1 1 0 1 0 278 829 M288 827 A1 1 0 1 0 288 829';
  static const profile =
      'M375 820 A11 11 0 1 0 353 820 A11 11 0 1 0 375 820 M364 812 A3.5 3.5 0 1 0 364 819 A3.5 3.5 0 1 0 364 812 M357 827 Q364 819 371 827';
  static const clock =
      'M94 752 A4 4 0 1 0 94 760 A4 4 0 1 0 94 752 M94 753 L94 756 L97 757 M92 750 L96 750 M91 760 L90 762 M97 760 L98 762';
  static const check = 'M-3 0 L-0.5 2.5 L4 -3.5';

  static const brand = FhrPill('lumi', 199.5, 75.33, 40.5, 19.33, 10, 90.67);
  static const pointBrands = [
    FhrPill('lumi', 16.33, 370.67, 27.67, 17.67, 8.8, 383.67, -5),
    FhrPill('wow', 44.33, 370.67, 35, 17.67, 8.8, 383.67, 4),
  ];
  static const up = FhrBox(273.67, 393.67, 27.67, 17);
  static const chips = [
    FhrChip(5, FhrBox(15.33, 510.67, 48.33, 36.33), 535, FhrFont(15.7, 3, 0)),
    FhrChip(8, FhrBox(69.33, 510.67, 48.33, 36.33), 535, FhrFont(16, 3, 0)),
    FhrChip(10, FhrBox(123.33, 510.67, 48.33, 36.33), 535, FhrFont(16.3, 2, 1)),
    FhrChip(15, FhrBox(177.67, 510.67, 48, 36.33), 535, FhrFont(15.6, 3, 1.67)),
    FhrChip(20, FhrBox(231.33, 510.67, 48.33, 36.33), 535, FhrFont(15.4, 3, 1)),
    FhrChip(25, FhrBox(285.33, 510.67, 48.33, 36.33), 535, FhrFont(16, 3, .67)),
    FhrChip(
      50,
      FhrBox(339.33, 510.67, 48.33, 36.33),
      535.33,
      FhrFont(16, 3, 0),
    ),
  ];
  static const chipRadius = 18.17;
  static const filterPanel = FhrBox(3, 579.33, 396, 294.67);
  static const filterPills = [
    (FhrPill('All', 15.33, 595, 59.33, 36.67, 18.33, 619), true),
    (FhrPill('Deals', 82.33, 595, 122.67, 37, 18.5, 619), false),
    (FhrPill('Pharmacy', 212, 594.67, 79.67, 37.33, 18.67, 619), false),
    (FhrPill('Beauty', 299, 595, 93, 37, 18.5, 619), false),
  ];
  static const taskCard = FhrBox(15, 647, 373, 127.33);
  static const taskIcon = FhrBox(27.67, 659, 49.33, 49.33);
  static const taskRewardPill = FhrPill(
    '+200',
    311,
    661,
    36,
    18.33,
    8.5,
    675,
    -6,
  );
  static const taskRewardUp = FhrPill(
    'UP',
    348.33,
    661,
    27.33,
    17,
    8.5,
    674,
    3,
  );
  static const peek = FhrBox(18, 784, 367, 125);
  static const tabBar = FhrBox(3, 797, 396, 77);
  static const cartBadgePill = FhrPill(
    '15',
    281.33,
    800.67,
    22.67,
    19.67,
    10,
    815.67,
  );

  static const rayAngles = [
    -173.0,
    -158,
    -143,
    -130,
    -119,
    -108,
    -96,
    -84,
    -71,
    -58,
    -44,
    -29,
    -15,
    -3,
  ];
  static const rayStrengths = [
    .45,
    .55,
    .48,
    .72,
    .61,
    .6,
    .76,
    .59,
    .72,
    .55,
    .68,
    .69,
    .38,
    .33,
  ];

  static const badge = 'M302 154 C326 165 348 191 352 218';
  static const badgeBaseline = 'M298 158 C322 169 344 195 348 222';
  static const badgeHighlight = 'M298 158.65 C322 169.65 344 195.65 348 222.65';
  static const tagView = FhrBox(280, 136, 92, 112);
}

typedef _T = FhrTheme;

/// A minimal SVG path reader (absolute M L Q C A Z), for the theme's icon strings.
Path fhrPath(String d) {
  final path = Path();
  final tokens = RegExp(
    r'[MLQCAZ]|-?\d*\.?\d+',
  ).allMatches(d).map((m) => m[0]!).toList();
  var i = 0;
  double n() => double.parse(tokens[i++]);
  var cmd = 'M';
  while (i < tokens.length) {
    if (RegExp(r'[MLQCAZ]').hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        path.moveTo(n(), n());
        cmd = 'L';
      case 'L':
        path.lineTo(n(), n());
      case 'Q':
        path.quadraticBezierTo(n(), n(), n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      case 'A':
        final rx = n(), ry = n(), rot = n(), large = n() != 0, sweep = n() != 0;
        path.arcToPoint(
          Offset(n(), n()),
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        path.close();
    }
  }
  return path;
}

/// Inter in four weights, drawn per run with the reference's tracking and no kerning, the ink of
/// the first glyph starting at x (the Android twin's getTextBounds bearing).
class FhrType {
  static const _families = [
    'FrostHeartRewardsInterRegular',
    'FrostHeartRewardsInterMedium',
    'FrostHeartRewardsInterSemiBold',
    'FrostHeartRewardsInterBold',
  ];

  /// Left ink bearings of Inter's glyphs, in ems (xMin / unitsPerEm from the font files).
  static const _bearing = {
    3: {
      '0': .0376,
      '1': .03076,
      '2': .04395,
      '3': .04053,
      '4': .0376,
      '5': .03613,
      '6': .0376,
      '7': .02832,
      '8': .0376,
      '9': .0376,
      'U': .05859,
      'D': .05957,
      's': .03174,
      'l': .05615,
    },
    2: {'m': .06738, 'T': .04053, 'a': .03711, 'o': .04346},
    0: {'S': .04639, 'a': .04102},
  };
  static double bearing(String text, FhrFont f) =>
      (_bearing[f.weight]?[text[0]] ?? 0) * f.size;

  static TextStyle style(FhrFont f, int color) => TextStyle(
    fontFamily: _families[f.weight],
    fontSize: f.size,
    letterSpacing: f.tracking,
    color: Color(color),
    fontFeatures: const [
      FontFeature.disable('kern'),
      FontFeature.disable('liga'),
      FontFeature.disable('calt'),
    ],
  );

  final _cache = <(String, FhrFont, int), (TextPainter, double)>{};

  (TextPainter, double) painter(String text, FhrFont f, int color) =>
      _cache[(text, f, color)] ??= () {
        final p = TextPainter(
          text: TextSpan(text: text, style: style(f, color)),
          textDirection: TextDirection.ltr,
        )..layout();
        return (p, p.computeDistanceToActualBaseline(TextBaseline.alphabetic));
      }();

  /// The run's width as the reference measures it (no tracking after the last glyph).
  double width(String text, FhrFont f) =>
      painter(text, f, _T.white).$1.width - f.tracking;

  void draw(
    Canvas c,
    String text,
    double x,
    double y,
    FhrFont f,
    int color, {
    double? center,
    bool inkStart = true,
  }) {
    final (p, base) = painter(text, f, color);
    final left = center != null
        ? x + (center - (p.width - f.tracking)) / 2
        : inkStart
        ? x - bearing(text, f)
        : x;
    p.paint(c, Offset(left, y - base));
  }
}

/// The fixed page recorded once, and the counters and chips drawn per frame (FrostHeartRewardsPage).
class FrostHeartRewardsPage {
  FrostHeartRewardsPage(this.type);
  final FhrType type;
  final _fill = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _layer = Paint();
  static final _paths = <String, Path>{};
  static Path path(String svg) => _paths[svg] ??= fhrPath(svg);

  void _rr(Canvas c, FhrBox b, double r, int color, [double alpha = 1]) {
    _fill
      ..shader = null
      ..color = Color(
        color,
      ).withValues(alpha: Color(color).a * _M.clamp(alpha));
    c.drawRRect(RRect.fromRectAndRadius(b.rect, Radius.circular(r)), _fill);
  }

  void _stroke(Canvas c, String svg, int color, double w) {
    _line
      ..shader = null
      ..color = Color(color)
      ..strokeWidth = w;
    c.drawPath(path(svg), _line);
  }

  void _pill(
    Canvas c,
    FhrPill b,
    int color,
    FhrFont font, [
    int ink = _T.white,
  ]) {
    c.save();
    if (b.rotation != 0) {
      c.translate(b.x + b.w / 2, b.y + b.h / 2);
      c.rotate(b.rotation * math.pi / 180);
      c.translate(-(b.x + b.w / 2), -(b.y + b.h / 2));
    }
    _rr(c, FhrBox(b.x, b.y, b.w, b.h), b.r, color);
    type.draw(c, b.text, b.x, b.baseline, font, ink, center: b.w);
    c.restore();
  }

  /// Navigation, points labels, daily heading, filters, task card and tabs: what never moves.
  ui.Picture record() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    _base(c);
    _points(c);
    return recorder.endRecording();
  }

  void _points(Canvas c) {
    for (var i = 0; i < 2; i++) {
      _pill(
        c,
        _T.pointBrands[i],
        i == 0 ? _T.pink : _T.violet,
        _T.pill.sized(i == 0 ? 10.8 : 12.8),
      );
    }
    type.draw(c, 'To the next level', 190.67, 380.67, _T.nextTitle, _T.text);
    _stroke(c, 'M347 372 L350 375.5 L347 379', _T.body, 1.6);
    type.draw(c, 'and \$150', 193, 441.33, _T.amount, _T.text);
    type.draw(c, 'of \$150', 291, 442.33, _T.fraction, _T.muted);
  }

  void _base(Canvas c) {
    _stroke(c, _T.back, _T.pink, 1.8);
    _stroke(c, _T.chat, _T.text, 1.6);
    type.draw(c, 'my', 166, 91.67, _T.nav, _T.text);
    _pill(c, _T.brand, _T.pink, _T.navBrand);
    type.draw(c, 'UPs every day!', 16.33, 491.67, _T.heading, _T.text);
    _stroke(c, 'M176 480 L182 486 L176 492', _T.text, 1.8);
    _rr(c, _T.filterPanel, 29.33, _T.panel);
    for (final (b, selected) in _T.filterPills) {
      _pill(
        c,
        b,
        selected ? _T.white : _T.chip,
        _T.filter,
        selected ? _T.black : _T.body,
      );
    }
    // The last pill fades into the panel at the right edge.
    _fill.shader = ui.Gradient.linear(
      const Offset(354, 0),
      const Offset(394, 0),
      const [Color(0x001A1A1C), Color(_T.panel)],
    );
    c.drawRect(const Rect.fromLTRB(354, 590, 399, 636), _fill);
    _fill.shader = null;
    _rr(c, _T.taskCard, 25, _T.card);
    _rr(c, _T.peek, 26, _T.card);
    // The task's glass medallion is vector-drawn.
    const b = _T.taskIcon;
    _fill.shader = ui.Gradient.linear(
      Offset(b.x, b.y),
      Offset(b.x + b.w, b.y + b.h),
      const [
        Color(0xFFDFB5FF),
        Color(0xFF9A42E8),
        Color(0xFFF448F2),
        Color(0xFFDDCAFF),
      ],
      const [0, .28, .65, 1],
    );
    c.drawCircle(Offset(b.cx, b.cy), b.w / 2, _fill);
    _fill.shader = null;
    _line
      ..color = const Color(0xFFF0DDFF)
      ..strokeWidth = 1.3;
    c.drawCircle(Offset(b.cx, b.cy), b.w / 2 - 1, _line);
    type.draw(
      c,
      'lumi',
      b.x,
      b.y + 32,
      const FhrFont(17.5, 3, -1.1),
      _T.white,
      center: b.w,
    );
    type.draw(
      c,
      'Discover more at lumi:',
      88.67,
      675.67,
      _T.taskTitle,
      _T.text,
    );
    type.draw(c, 'sportswear essentials', 88.67, 694.33, _T.taskTitle, _T.text);
    type.draw(
      c,
      "See what's in our latest collection",
      88.67,
      718.67,
      _T.taskBody,
      _T.body,
    );
    type.draw(
      c,
      'and choose a new favourite',
      88.67,
      736.67,
      _T.taskBody,
      _T.body,
    );
    _pill(c, _T.taskRewardPill, 0xFF49494B, _T.taskReward);
    _pill(c, _T.taskRewardUp, _T.orange, _T.pill);
    type.draw(c, '2h 58m', 107, 760.33, _T.taskTimer, _T.timer);
    _stroke(c, _T.clock, _T.timer, 1.3);
    // The peek only needs its top arc: the tab bar covers the rest.
    _fill.color = const Color(_T.violet);
    c.drawCircle(const Offset(52, 815), 23, _fill);
    _rr(c, _T.tabBar, 0, _T.panel);
    _stroke(c, _T.home, _T.activeTab, 1.9);
    _stroke(c, _T.list, _T.tab, 2.2);
    _stroke(c, _T.wallet, _T.tab, 2);
    _stroke(c, _T.cart, _T.tab, 2);
    _stroke(c, _T.profile, _T.tab, 1.8);
    _pill(c, _T.cartBadgePill, _T.badgeRed, _T.cartBadge);
  }

  // ----- Live state: balance, the next-level line and the daily chips. -----

  static const _ghost = 0x40FFFEFF;
  late final _digitX = () {
    double adv(String d) =>
        type.painter(d, _T.balance, _T.text).$1.width - _T.balance.tracking;
    final w0 = adv('1'), w1 = adv('6'), w2 = adv('5');
    return [
      17.67,
      17.67 + w0 + 10.5,
      17.67 + w0 + w1 + 12,
      17.67 + w0 + w1 + w2 + 13.5,
    ];
  }();

  /// Odometer digits: each column rolls 53 pt per digit and carries only through nines.
  void _balance(Canvas c, FrostHeartScene s) {
    const f = _T.balance;
    final value = s.balance;
    c.save();
    c.clipRect(const Rect.fromLTRB(12, 396, 172, 449));
    for (var k = 0; k < 4; k++) {
      final power = math.pow(10, 3 - k).toDouble();
      final integral = value.floorToDouble();
      final frac = value - integral;
      final carry = k == 3
          ? frac
          : (integral % power == power - 1 ? frac : 0.0);
      final shift = ((value / power).floorToDouble() % 10 + carry) * -53;
      final blur = (math.sin((value % 1) * math.pi)).abs() * .75;
      final x = _digitX[k];
      c.save();
      c.clipRect(Rect.fromLTRB(x - 1, 397, x + 33, 448));
      c.translate(0, shift);
      final first = (-shift / 53).floor().clamp(0, 10);
      for (var i = math.max(0, first - 1); i <= math.min(10, first + 1); i++) {
        final d = '${i % 10}';
        final px = x - FhrType.bearing(d, f);
        type.draw(c, d, px, 441.33 + i * 53, f, _T.text, inkStart: false);
        // A whisper of vertical motion blur while a column rolls.
        if (blur > .05) {
          type.draw(
            c,
            d,
            px,
            441.33 + i * 53 - blur,
            f,
            _ghost,
            inkStart: false,
          );
          type.draw(
            c,
            d,
            px,
            441.33 + i * 53 + blur,
            f,
            _ghost,
            inkStart: false,
          );
        }
      }
      c.restore();
    }
    c.restore();
  }

  String _balanceText(double v) {
    final r = v.round();
    return '${r ~/ 1000} ${(r % 1000).toString().padLeft(3, '0')}';
  }

  void _faded(Canvas c, Rect bounds, double alpha, void Function() draw) {
    if (alpha <= .001) return;
    if (alpha >= .999) {
      draw();
      return;
    }
    c.saveLayer(bounds, _layer..color = Color.fromRGBO(0, 0, 0, alpha));
    draw();
    c.restore();
  }

  /// Reduced Motion keeps the glyphs in place and fades the old balance into the new one.
  void _reducedBalance(Canvas c, FrostHeartScene s) {
    final x = 17.67 - FhrType.bearing('1', _T.balance);
    const bounds = Rect.fromLTRB(0, 390, 200, 452);
    _faded(c, bounds, 1 - s.numberFade, () {
      type.draw(
        c,
        _balanceText(s.balanceFrom),
        x,
        441.33,
        _T.balance,
        _T.text,
        inkStart: false,
      );
    });
    _faded(c, bounds, s.numberFade, () {
      type.draw(
        c,
        _balanceText(s.balanceTo),
        x,
        441.33,
        _T.balance,
        _T.text,
        inkStart: false,
      );
    });
  }

  late final _check = path(_T.check);
  late final _checkMetric = _check.computeMetrics().first;
  static final _chipFill = ui.Gradient.linear(
    Offset.zero,
    const Offset(48.33, 36.33),
    const [Color(0xFFE123D9), Color(0xFFA63BEA)],
  );

  void _chip(Canvas c, int i, double age, bool reduced) {
    final chip = _T.chips[i];
    final b = chip.body;
    final fillAmount = i < 2
        ? 1.0
        : (age < 0 ? 0.0 : (reduced ? 1.0 : _M.ease(_M.seg(age, 0, .18))));
    final fillOpacity = i < 2
        ? 1.0
        : (reduced ? _M.ease(_M.seg(age, 0, .16)) : 1.0);
    final scale = reduced || i < 2 || age < 0
        ? 1.0
        : age < .12
        ? 1 - .03 * _M.out(_M.seg(age, 0, .12))
        : .97 + .03 * _M.out(_M.seg(age, .12, .36));
    c.save();
    c.translate(b.cx, b.cy);
    c.scale(scale);
    c.translate(-b.cx, -b.cy);
    _rr(c, b, _T.chipRadius, _T.chip);
    if (fillAmount > 0 && fillOpacity > 0) {
      c.save();
      c.clipRect(Rect.fromLTWH(b.x, b.y, b.w * fillAmount, b.h));
      c.translate(b.x, b.y);
      _fill
        ..shader = _chipFill
        ..color = Color.fromRGBO(255, 255, 255, fillOpacity);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, b.w, b.h),
          const Radius.circular(_T.chipRadius),
        ),
        _fill,
      );
      _fill.shader = null;
      c.restore();
    }
    final text = '${chip.value}';
    type.draw(
      c,
      text,
      b.cx - type.width(text, chip.font) / 2,
      chip.baseline,
      chip.font,
      _T.text,
      inkStart: false,
    );
    final checkOpacity = i < 2 ? 1.0 : _M.seg(age, .12, .18);
    if (checkOpacity > 0) {
      final checkScale = i < 2 || reduced
          ? 1.0
          : .95 + .05 * _M.out(_M.seg(age, .12, .28));
      final end = i < 2 || reduced ? 1.0 : _M.seg(age, .16, .32);
      c.save();
      c.translate(b.x + b.w - 8, b.y + 8);
      c.scale(checkScale);
      _fill.color = Color.fromRGBO(0x16, 0x16, 0x19, checkOpacity);
      c.drawCircle(Offset.zero, 9, _fill);
      _fill.color = Color.fromRGBO(0x28, 0x27, 0x2D, checkOpacity);
      c.drawCircle(Offset.zero, 7.4, _fill);
      if (end > 0) {
        _line
          ..shader = null
          ..color = Color.fromRGBO(255, 255, 255, checkOpacity)
          ..strokeWidth = 1.8;
        c.drawPath(
          end >= 1
              ? _check
              : _checkMetric.extractPath(0, _checkMetric.length * end),
          _line,
        );
      }
      c.restore();
    }
    c.restore();
  }

  /// One copy of the counters: the live scene, or the resting one while the return cross-fades.
  void drawState(
    Canvas c,
    FrostHeartScene s,
    List<double> chipAges,
    bool reduced,
    double alpha,
  ) {
    _faded(c, const Rect.fromLTRB(0, 380, 402, 568), alpha, () {
      if (reduced) {
        _reducedBalance(c, s);
      } else {
        _balance(c, s);
      }
      final levelUp = _M.ease(_M.clamp((s.balance - 1714) / 6));
      final more = 1 - levelUp;
      _faded(c, const Rect.fromLTRB(185, 385, 345, 418), more, () {
        _rr(c, _T.up, 8.5, _T.orange);
        type.draw(c, 'UP', 279.5, 406.67, _T.pill, _T.white, inkStart: false);
        type.draw(
          c,
          'of 500',
          310.33,
          410,
          _T.fraction,
          _T.muted,
          inkStart: false,
        );
        type.draw(
          c,
          '${s.remaining.round()} more',
          192.33,
          409.67,
          _T.remaining,
          _T.text,
          inkStart: false,
        );
      });
      _faded(c, const Rect.fromLTRB(185, 385, 345, 418), levelUp, () {
        type.draw(
          c,
          'Level up ›',
          192.33,
          409.67,
          _T.remaining,
          _T.pink,
          inkStart: false,
        );
      });
      for (var i = 0; i < 7; i++) {
        _chip(c, i, chipAges[i], reduced);
      }
    });
  }

  /// RAYS_SKSL at rest (charge, burst, hue, angle and tilt all zero), evaluated once on the CPU
  /// into RGBA bytes ([scale] pixels per point, 402 × 540 points).
  static ({int w, int h, List<int> pixels}) rays(double scale) {
    final w = (402 * scale).round(), h = (540 * scale).round();
    final pixels = List<int>.filled(w * h * 4, 255);
    final angles = [for (final a in _T.rayAngles) a * math.pi / 180];
    final widths = [for (var i = 0; i < 14; i++) .025 + (i % 3) * .009];
    int channel(double v) => (v.clamp(0.0, 1.0) * 255).round();
    for (var py = 0; py < h; py++) {
      final y = (py + .5) / scale, qy = y - 203;
      for (var px = 0; px < w; px++) {
        final x = (px + .5) / scale, qx = x - 177;
        final a = math.atan2(qy, qx);
        var beam = 0.0;
        for (var i = 0; i < 14; i++) {
          var d = (a - angles[i]).abs();
          d = math.min(d, 2 * math.pi - d);
          final z = d / widths[i];
          beam += _T.rayStrengths[i] * math.exp(-.5 * z * z);
        }
        final dist = math.sqrt(qx * qx + qy * qy);
        beam *=
            _M.clamp(dist / 145) *
            math.exp(-dist / 440) *
            _M.clamp((510 - y) / 270);
        final lum = beam * .082;
        var r = .07451 + lum, g = r, b = r;
        final gx = (x - 191) / 57, gy = (y - 370) / 32;
        final glow = math.exp(-.5 * (gx * gx + gy * gy));
        r += .32 * glow;
        g += .1412 * glow;
        b += .36 * glow;
        final rx = (x - 266) / 29, ry = (y - 345) / 43;
        final rim = math.exp(-.5 * (rx * rx + ry * ry));
        r += .36 * rim;
        g += .09 * rim;
        b += .31 * rim;
        final n =
            (_M.hash((x * 3).floorToDouble() * 7.13 + (y * 3).floorToDouble()) -
                .5) *
            .002;
        final o = (py * w + px) * 4;
        pixels[o] = channel(r + n);
        pixels[o + 1] = channel(g + n);
        pixels[o + 2] = channel(b + n);
      }
    }
    return (w: w, h: h, pixels: pixels);
  }
}
