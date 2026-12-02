part of 'pickle_flavour_wipe.dart';

const _white = Color(0xffffffff);
const _cream = Color(0xfffff4e0);
const _gold = Color(0xffffc93c);
const _black = Color(0xff000000);
const _rad = math.pi / 180;
const _jarHeight = 272.0;

class _Item {
  const _Item(
    this.food,
    this.x,
    this.y,
    this.width,
    this.turn, {
    this.flip = false,
  });
  final int food;
  final double x, y, width, turn;
  final bool flip;
}

class _Leaf {
  const _Leaf(this.x, this.y, this.length, this.turn);
  final double x, y, length, turn;
}

class _Page {
  const _Page(
    this.title,
    this.subtitle,
    this.line,
    this.price,
    this.weight,
    this.cta,
    this.colors,
    this.jar,
    this.label,
    this.items,
    this.leaves,
  );
  final String title, subtitle, line, price, weight, cta, label;
  final List<int> colors;
  final int? jar;
  final List<_Item> items;
  final List<_Leaf> leaves;
}

const _pages = [
  _Page(
    'Mango',
    'Mixed Pickle',
    'Green mango, carrot & lime in mustard oil',
    r'$6.90',
    '350 g jar',
    'Add to basket',
    [0x8a3bc4, 0x6e22a8, 0x4e1588, 0xd2a6f5],
    0,
    'MIXED PICKLE',
    [_Item(0, -118, 40, 172, -18), _Item(1, 124, 72, 146, 8)],
    [
      _Leaf(-150, -46, 34, -38),
      _Leaf(146, -30, 30, 42),
      _Leaf(-46, 150, 28, 196),
    ],
  ),
  _Page(
    'Lime',
    'Chilli Pickle',
    'Sun-cured lime & green chilli, nice and sharp',
    r'$6.50',
    '350 g jar',
    'Add to basket',
    [0xea3b4c, 0xd21f35, 0xa3112b, 0xffb0b8],
    1,
    'CHILLI PICKLE',
    [_Item(1, -122, 66, 154, -10), _Item(0, 120, 38, 164, 18, flip: true)],
    [
      _Leaf(-146, -40, 32, -30),
      _Leaf(150, -44, 34, 50),
      _Leaf(58, 152, 26, 160),
    ],
  ),
  _Page(
    'Garlic',
    'Whole Clove Pickle',
    'Slow-pickled cloves with red chilli & fennel',
    r'$7.20',
    '350 g jar',
    'Add to basket',
    [0x5daae8, 0x3d8fd6, 0x2869b3, 0xbfe2ff],
    2,
    'GARLIC PICKLE',
    [_Item(2, -120, 68, 156, -8), _Item(2, 128, 88, 108, 20, flip: true)],
    [
      _Leaf(-148, -36, 30, -42),
      _Leaf(144, -26, 32, 36),
      _Leaf(-60, 152, 26, 200),
    ],
  ),
  _Page(
    'Trio',
    'Tasting Box',
    'Order your favourites now!',
    r'$18.50',
    '3 × 350 g',
    'Add the box',
    [0x35a36b, 0x1f8050, 0x125f3a, 0xa5ebc4],
    null,
    '',
    [
      _Item(0, -112, 156, 150, -22),
      _Item(1, 18, 178, 100, 12),
      _Item(2, 132, 156, 100, -10),
    ],
    [
      _Leaf(-156, -120, 30, -30),
      _Leaf(158, -108, 28, 60),
      _Leaf(-40, 96, 24, 170),
    ],
  ),
];

class _Layout {
  const _Layout(this.height, this.top, this.bottom);
  final double height, top, bottom;
  double get barY => top + 26;
  double get titleY => top + 150;
  double get jarY => top + 366;
  double get cta => height - bottom - 72;
  double get lineY => cta - 64;
  double get dotsY => cta - 30;
  Rect get bounds => Rect.fromLTWH(0, 0, _width, height);
}

class _Artwork {
  _Artwork(this.foods, List<ui.Image> jars)
    : jars = List.generate(
        jars.length,
        (index) => _printLabel(jars[index], index),
      );

  final List<ui.Image> foods;
  final List<ui.Picture> jars;

  static _Artwork? ready;
  static Future<_Artwork>? _pending;

  static Future<_Artwork> load() => _pending ??= _decode();

  static Future<_Artwork> _decode() async {
    const names = [
      'carrot',
      'lime',
      'garlic',
      'jar-mango',
      'jar-lime',
      'jar-garlic',
    ];
    final images = await Future.wait(
      names.map((name) async {
        final data = await rootBundle.load(
          'lib/blocks/carousels/pickle_flavour_wipe/assets/$name.webp',
        );
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        try {
          return (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      }),
    );
    return ready = _Artwork(images.sublist(0, 3), images.sublist(3));
  }

  static ui.Picture _printLabel(ui.Image image, int index) {
    final page = _pages[index];
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final width = _jarHeight * image.width / image.height;
    final y = _jarHeight * const [.597, .558, .625][index] - _jarHeight / 2;
    _bitmap(
      canvas,
      image,
      Rect.fromCenter(center: Offset.zero, width: width, height: _jarHeight),
    );
    _text(
      canvas,
      'jarful',
      Offset(0, y - 23),
      13,
      _cream,
      weight: FontWeight.w900,
      family: 'PickleFlavourWipeFigtreeBlack',
    );
    canvas.drawLine(
      Offset(-16, y - 12),
      Offset(16, y - 12),
      Paint()
        ..color = const Color(0xe6ffc93c)
        ..strokeWidth = .8,
    );
    _text(
      canvas,
      page.title,
      Offset(0, y + 5),
      23,
      _cream,
      weight: FontWeight.w700,
      family: 'PickleFlavourWipeFrauncesItalic',
    );
    _text(
      canvas,
      page.label,
      Offset(0, y + 25),
      6.5,
      _gold,
      weight: FontWeight.w700,
      kerning: 1.6,
    );
    return recorder.endRecording();
  }
}

void _bitmap(Canvas c, ui.Image image, Rect dest, [double alpha = 1]) =>
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dest,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = _white.withValues(alpha: alpha),
    );

TextPainter _flavourText(
  String value,
  double size,
  Color color,
  FontWeight weight, {
  String? family,
  double kerning = 0,
}) {
  final style = typeStyle(
    size,
    color,
    weight: weight,
    family: family,
    kerning: kerning,
  );
  return textPainter(
    value,
    style.copyWith(
      fontFamilyFallback: family == null ? null : [systemFamily(size)],
    ),
  );
}

void _text(
  Canvas c,
  String value,
  Offset at,
  double size,
  Color color, {
  FontWeight weight = FontWeight.w500,
  double anchor = .5,
  String? family,
  double kerning = 0,
}) {
  final text = _flavourText(
    value,
    size,
    color,
    weight,
    family: family,
    kerning: kerning,
  );
  text.paint(c, Offset(at.dx - text.width * anchor, at.dy - text.height / 2));
}

double _hash(double x) {
  final value = math.sin(x * 12.9898 + 78.233) * 43758.5453;
  return value - value.floor();
}

final ui.Picture _pattern = _recordPattern();

ui.Picture _recordPattern() {
  final recorder = ui.PictureRecorder();
  final c = Canvas(recorder)..clipRect(const Rect.fromLTWH(0, 0, 440, 1000));
  final leaf = Path()
    ..moveTo(-15, 0)
    ..quadraticBezierTo(0, -13, 15, 0)
    ..quadraticBezierTo(0, 13, -15, 0)
    ..close();
  for (var row = 0; row < 18; row++) {
    for (var col = 0; col < 8; col++) {
      final seed = row * 31 + col * 7 + .5;
      final x = col * 58 + (row.isEven ? 0 : 29) + (_hash(seed) - .5) * 22;
      final y = row * 58 + (_hash(seed + 1.3) - .5) * 22;
      final ink = Paint()
        ..color = _hash(seed + 3.7) > .62
            ? const Color(0x12ffffff)
            : const Color(0x16000000);
      c
        ..save()
        ..translate(x, y)
        ..rotate(_hash(seed + 2.1) * 2 * math.pi);
      if (_hash(seed + 5.9) > .5) {
        c.drawPath(leaf, ink);
      } else {
        c.drawArc(
          const Rect.fromLTWH(-14, -14, 28, 28),
          -2.2,
          1.7,
          false,
          ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 8
            ..strokeCap = StrokeCap.round,
        );
      }
      c.restore();
    }
  }
  return recorder.endRecording();
}

class _FlavourPainter extends CustomPainter {
  _FlavourPainter(this.state, this.art, this.layout, this.scale)
    : super(repaint: state._frames);

  final _PickleFlavourWipeState state;
  final _Artwork? art;
  final _Layout layout;
  final double scale;

  @override
  bool shouldRepaint(covariant _FlavourPainter oldDelegate) => true;

  @override
  void paint(Canvas c, Size size) {
    c
      ..save()
      ..scale(scale)
      ..clipRect(layout.bounds);
    final scene = state._scene;
    _scene(c, scene, state._ambient);
    _chrome(c, scene);
    c.restore();
  }

  void _scene(Canvas c, _Scene scene, double ambient) {
    final reveal = scene.reveal;
    if (scene.fade >= 0 || scene.from == scene.to || reveal <= 0) {
      _page(c, _pages[scene.from], scene.fromAge, ambient);
      if (scene.fade >= 0) {
        paintGroup(
          c,
          layout.bounds,
          scene.fade,
          () => _page(c, _pages[scene.to], scene.toAge, ambient),
        );
      }
      return;
    }

    final dir = scene.dir;
    final push = dir * reveal.clamp(0, 1.2);
    _page(
      c,
      _pages[scene.from],
      scene.fromAge,
      ambient,
      push: -36 * push,
      patternPush: -14 * push,
    );

    final h = layout.height;
    final slant = h / 2 / math.tan(64 * _rad);
    final travel = _width + 2 * slant + 48;
    final x = dir > 0
        ? _width + slant + 24 - reveal * travel
        : -slant - 24 + reveal * travel;
    final top = Offset(x + slant, -2);
    final bottom = Offset(x - slant, h + 2);
    final mid = Offset(x, h / 2);
    final normal = Offset(h, 2 * slant);
    final outward = normal * (-dir / normal.distance);
    final shadow = Path()
      ..addPolygon([
        top,
        bottom,
        bottom + outward * 30,
        top + outward * 30,
      ], true);
    c.drawPath(
      shadow,
      Paint()
        ..shader = ui.Gradient.linear(mid, mid + outward * 30, const [
          Color(0x42000000),
          Color(0x00000000),
        ]),
    );

    final far = dir > 0
        ? math.max(_width, top.dx) + 60
        : math.min(0.0, bottom.dx) - 60;
    final region = Path()
      ..addPolygon([top, Offset(far, -2), Offset(far, h + 2), bottom], true);
    c
      ..save()
      ..clipPath(region);
    final rest = dir * (1 - clamp01(reveal));
    _page(
      c,
      _pages[scene.to],
      scene.toAge,
      ambient,
      push: 24 * rest,
      patternPush: 14 * rest,
    );
    c.drawRect(
      layout.bounds,
      Paint()
        ..shader = ui.Gradient.linear(mid, mid - outward * 46, const [
          Color(0x29ffffff),
          Color(0x00ffffff),
        ]),
    );
    c.restore();
    c.drawLine(
      top,
      bottom,
      Paint()
        ..color = rgb(_pages[scene.to].colors[3])
        ..strokeWidth = 3.2,
    );
    c.drawLine(
      top,
      bottom,
      Paint()
        ..color = const Color(0xbfffffff)
        ..strokeWidth = 1,
    );
  }

  void _page(
    Canvas c,
    _Page page,
    double age,
    double ambient, {
    double push = 0,
    double patternPush = 0,
  }) {
    c.drawRect(
      layout.bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, layout.height),
          [rgb(page.colors[0]), rgb(page.colors[1]), rgb(page.colors[2])],
          const [0, .46, 1],
        ),
    );
    c
      ..save()
      ..translate(-24 + patternPush, 0)
      ..drawPicture(_pattern)
      ..restore();
    final glow = Offset(196 + push, layout.jarY - 10);
    c.drawCircle(
      glow,
      230,
      Paint()
        ..shader = ui.Gradient.radial(glow, 230, const [
          Color(0x2bffffff),
          Color(0x00ffffff),
        ]),
    );

    c
      ..save()
      ..translate(push, 0);
    final jy = layout.jarY;
    if (art != null) {
      for (var i = 0; i < page.items.length; i++) {
        _item(c, page.items[i], i, jy, age, ambient);
      }
      final jar = page.jar;
      if (jar != null) {
        final enter = _step(age - .22, .62, .6);
        final dy = 300 * (1 - enter) + 3 * _wave(ambient, 5, .4);
        final turn = -6 + 20 * (1 - enter) + .8 * _wave(ambient, 4, 1.1);
        _shadow(
          c,
          Offset(206, jy + .43 * _jarHeight + dy),
          230,
          66,
          .3 * clamp01(enter),
        );
        _jar(c, jar, Offset(196, jy + dy), turn, .9 + .1 * enter);
      } else {
        for (final j in const [0, 2, 1]) {
          final enter = _step(age - .22 - .09 * j, .62, .6);
          final x = 196 + (j - 1) * 118.0;
          final y =
              jy - 14 + 260 * (1 - enter) + 2.5 * _wave(ambient, 5, j * .9);
          _shadow(c, Offset(x + 6, y + 61.6), 140, 40, .28 * clamp01(enter));
          _jar(
            c,
            const [2, 1, 0][j],
            Offset(x, y),
            (j - 1) * 4 + 16 * (1 - enter),
            140 / _jarHeight,
          );
        }
      }
    }
    for (var i = 0; i < page.leaves.length; i++) {
      _leaf(c, page.leaves[i], i, jy, age, ambient);
    }
    _title(c, page, age);
    _copy(c, page, age);
    c.restore();
  }

  void _jar(Canvas c, int index, Offset at, double turn, double scale) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn * _rad)
      ..scale(scale)
      ..drawPicture(art!.jars[index])
      ..restore();
  }

  void _shadow(Canvas c, Offset at, double w, double h, double opacity) {
    if (opacity <= .005) return;
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(1, h / w);
    c.drawCircle(
      Offset.zero,
      w / 2,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, w / 2, [
          _black.withValues(alpha: opacity),
          const Color(0x00000000),
        ]),
    );
    c.restore();
  }

  void _item(
    Canvas c,
    _Item item,
    int i,
    double y,
    double age,
    double ambient,
  ) {
    final enter = _ingredientIn(age, i);
    if (enter <= .001) return;
    final image = art!.foods[item.food];
    final x = 196 + item.x * enter;
    final dy = y + item.y * enter + 5 * _wave(ambient, 5, 1.3 + i * 2.1);
    final turn = item.turn - 30 * (1 - enter) + 3 * _wave(ambient, 4, i * 1.7);
    final scale = .2 + .8 * enter;
    c
      ..save()
      ..translate(x, dy)
      ..rotate(turn * _rad)
      ..scale(item.flip ? -scale : scale, scale);
    _bitmap(
      c,
      image,
      Rect.fromCenter(
        center: Offset.zero,
        width: item.width,
        height: item.width * image.height / image.width,
      ),
      clamp01(enter * 3),
    );
    c.restore();
  }

  void _leaf(
    Canvas c,
    _Leaf leaf,
    int i,
    double y,
    double age,
    double ambient,
  ) {
    final enter = _ingredientIn(age, i + 2);
    if (enter <= .001) return;
    final s = leaf.length * (.3 + .7 * enter);
    final turn = leaf.turn + 40 * (1 - enter) + 8 * _wave(ambient, 3, i * 2.3);
    c
      ..save()
      ..translate(
        196 + leaf.x * enter,
        y + leaf.y * enter + 6 * _wave(ambient, 5, 2.4 + i * 1.9),
      )
      ..rotate(turn * _rad);
    final alpha = clamp01(enter * 3);
    c.drawPath(
      Path()
        ..moveTo(-s / 2, 0)
        ..quadraticBezierTo(-s * .05, -s * .46, s / 2, 0)
        ..quadraticBezierTo(s * .05, s * .4, -s / 2, 0)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(Offset(0, -s * .25), Offset(0, s * .2), [
          rgb(0x6bbf4a, alpha),
          rgb(0x2e7a2c, alpha),
        ]),
    );
    c.drawPath(
      Path()
        ..moveTo(-s * .45, 0)
        ..quadraticBezierTo(0, -s * .08, s * .42, -s * .02),
      Paint()
        ..color = rgb(0x1f5a1e, .55 * alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9,
    );
    c.restore();
  }

  void _title(Canvas c, _Page page, double age) {
    final enter = _titleIn(age);
    final speed = (enter - _titleIn(age - 1 / 60)) * 18000;
    final text = _flavourText(
      page.title,
      92,
      _white,
      FontWeight.w900,
      family: 'PickleFlavourWipeFigtreeBlack',
    );
    final fit = math.min(1.0, 330 / math.max(text.width, 1));
    c
      ..save()
      ..translate(196 - 300 * (1 - enter), layout.titleY)
      ..rotate(-7 * _rad)
      ..scale(fit);
    _text(
      c,
      page.title,
      const Offset(0, 4),
      92,
      _black.withValues(alpha: .16 * clamp01(enter * 2)),
      weight: FontWeight.w900,
      family: 'PickleFlavourWipeFigtreeBlack',
    );
    if (speed > 40) {
      const ghost = [.32, .2, .12, .06];
      for (var i = 0; i < ghost.length; i++) {
        final dx = -speed * .011 * (i + 1) / fit;
        final rect = Rect.fromCenter(
          center: Offset(dx, 0),
          width: text.width,
          height: text.height,
        );
        paintGroup(
          c,
          rect,
          ghost[i] * clamp01(speed / 600),
          () => text.paint(c, rect.topLeft),
        );
      }
    }
    text.paint(c, Offset(-text.width / 2, -text.height / 2));
    final copy = _copyIn(age);
    if (copy > .001) {
      c.scale(1 / fit);
      _text(
        c,
        page.subtitle,
        Offset(text.width * fit / 2 - 4, 60 * fit + 8 * (1 - copy)),
        15,
        _cream.withValues(alpha: .92 * copy),
        weight: FontWeight.w600,
        anchor: 1,
      );
    }
    c.restore();
  }

  void _copy(Canvas c, _Page page, double age) {
    final fade = _copyIn(age);
    if (fade > .001) {
      final y = layout.lineY + 10 * (1 - fade);
      if (page.jar == null) {
        const words = ['Order your ', 'favourites', ' now!'];
        final texts = [
          for (var i = 0; i < words.length; i++)
            _flavourText(
              words[i],
              21,
              i == 1 ? _gold : _white,
              FontWeight.w700,
            ),
        ];
        var x =
            196 - texts.fold<double>(0, (sum, text) => sum + text.width) / 2;
        paintGroup(c, Rect.fromLTWH(0, y - 24, _width, 48), fade, () {
          for (final text in texts) {
            text.paint(c, Offset(x, y - text.height / 2));
            x += text.width;
          }
        });
      } else {
        _text(
          c,
          page.line,
          Offset(196, y),
          15,
          _cream.withValues(alpha: .88 * fade),
        );
      }
    }
    _text(
      c,
      page.price,
      Offset(24, layout.cta + 19),
      26,
      _white,
      anchor: 0,
      weight: FontWeight.w700,
    );
    _text(
      c,
      page.weight,
      Offset(24, layout.cta + 43),
      12,
      const Color(0xb8fff4e0),
      anchor: 0,
    );
    final button = RRect.fromRectAndRadius(
      Rect.fromLTWH(179, layout.cta, 190, 56),
      const Radius.circular(28),
    );
    c.drawRRect(
      button.shift(const Offset(0, 3)),
      Paint()..color = const Color(0x24000000),
    );
    c.drawRRect(button, Paint()..color = _cream);
    _text(
      c,
      page.cta,
      button.center,
      16,
      rgb(page.colors[2]),
      weight: FontWeight.w600,
    );
  }

  void _chrome(Canvas c, _Scene scene) {
    final y = layout.barY;
    final white = Paint()..color = _white;
    for (var i = 0; i < 3; i++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(24, y - 6.5 + i * 5.5, i == 1 ? 12 : 18, 2.2),
          const Radius.circular(1.1),
        ),
        white,
      );
    }
    final mark = _flavourText(
      'jarful',
      24,
      _white,
      FontWeight.w900,
      family: 'PickleFlavourWipeFigtreeBlack',
    );
    mark.paint(c, Offset(191 - mark.width / 2, y - mark.height / 2));
    c.drawCircle(
      Offset(197.5 + mark.width / 2, y + 6.5),
      3.5,
      Paint()..color = _gold,
    );
    c.drawCircle(Offset(349, y), 20, Paint()..color = const Color(0x29ffffff));
    final bag = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(341.5, y - 4, 15, 12.5),
          const Radius.circular(2.5),
        ),
      )
      ..moveTo(345, y - 4)
      ..cubicTo(345, y - 10.5, 353, y - 10.5, 353, y - 4);
    c.drawPath(
      bag,
      Paint()
        ..color = _white
        ..strokeWidth = 1.7
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );

    final reveal = scene.fade >= 0 ? scene.fade : clamp01(scene.reveal);
    var x = 161.0;
    for (var i = 0; i < _pages.length; i++) {
      final share =
          (i == scene.from ? 1 - reveal : 0.0) + (i == scene.to ? reveal : 0.0);
      final w = 8 + 14 * share;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, layout.dotsY - 4, w, 8),
          const Radius.circular(4),
        ),
        Paint()..color = _white.withValues(alpha: .4 + .55 * share),
      );
      x += w + 8;
    }
  }
}
