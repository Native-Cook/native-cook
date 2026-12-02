import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

const _dir = 'lib/blocks/details/city_event_hero';
const _headline = 'CityEventHeroBricolageHeadline';
const _wordmark = 'CityEventHeroArchivoWordmark';
const _white = Color(0xFFFFFFFF);

/// Shaders, the photo and its depth, light and LED maps, the guests' portraits. Loaded once.
abstract final class CityEventHeroResources {
  static ui.FragmentProgram? scene, mist;
  static ui.Image? city,
      fill,
      tower,
      near,
      backDepth,
      depth,
      lights,
      key,
      bloom,
      bloomKey,
      facade,
      glyphs;
  static final guests = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => glyphs != null && guests.length == 7;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    scene = await ui.FragmentProgram.fromAsset(
      '$_dir/city_event_hero_scene.frag',
    );
    mist = await ui.FragmentProgram.fromAsset(
      '$_dir/city_event_hero_mist.frag',
    );
    city = await _image('city.jpg');
    fill = await _image('fill.jpg');
    tower = await _image('tower.png');
    near = await _image('near.png');
    backDepth = await _image('backdepth.png');
    depth = await _image('depth.png');
    lights = await _image('lights.png');
    key = await _image('key.png');
    bloom = await _image('bloom.png');
    bloomKey = await _image('bloomkey.png');
    facade = await _image('facade.png');
    final guestImages = <ui.Image>[];
    for (var i = 1; i <= 7; i++) {
      guestImages.add(await _image('guest-$i.jpg'));
    }
    guests.addAll(guestImages);
    glyphs = await _image('glyphs.png');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

/// The 1206 x 2622 reference canvas (an iPhone screenshot) on this screen: x scales with the width, the
/// top group (y < 1000) hangs from the safe area, the rest stands on the bottom edge.
class CehGeometry {
  CehGeometry(this.width, this.height, this.topInset) : unit = width / 1206;
  final double width, height, topInset, unit;
  double get fontScale => width / 402;
  double x(double v) => v * unit;
  double y(double v) =>
      v < 1000 ? topInset + (v - 186) * unit : height - (2622 - v) * unit;
  Rect box(double bx, double by, double w, double h) =>
      Rect.fromLTRB(x(bx), y(by), x(bx + w), y(by + h));

  bool same(CehGeometry o) =>
      o.width == width && o.height == height && o.topInset == topInset;

  Rect get card => box(0, 181, 1206, 2195);
  Rect get like => box(49, 2228, 180, 99);
  Rect get share => box(254, 2228, 98, 99);
  Rect get more => box(376, 2228, 99, 99);
  Rect get view => box(787, 2228, 370, 99);
}

/// Hit areas (CityEventHeroTarget of the Kotlin build).
int cehTarget(Offset p, CehGeometry g) {
  if (p.dy >= g.y(1400) && p.dy <= g.y(1720)) return 2; // guests
  if (g.like.contains(p)) return 3;
  if (g.view.contains(p)) return 4;
  if (p.dy >= g.y(345) && p.dy < g.y(1400)) return 1; // sky
  return 0;
}

/// The fanned guest under [p] (slot index), or -1.
int cehGuestAt(Offset p, CehGeometry g, bool fanned, double slop) {
  if (!fanned) return -1;
  var selected = -1;
  var best = double.infinity;
  for (var slot = 0; slot < 7; slot++) {
    final fan = cehFannedSlots[slot];
    final d = (p - Offset(g.x(fan.cx), g.y(fan.cy))).distance;
    if (d <= g.x(cehSlots[slot].d / 2) + slop && d < best) {
      selected = slot;
      best = d;
    }
  }
  return selected;
}

TextStyle _sys(
  double size,
  Color color, {
  FontWeight? weight,
  double kerning = 0,
}) => typeStyle(size, color, weight: weight, kerning: kerning);

/// Everything drawn: the spatial photo with its two shader passes, the hour title, fireworks, haze,
/// scrims and the event UI. Static parts are recorded once per geometry as Pictures.
class CehRenderer {
  CehRenderer(this.g) {
    final r = CityEventHeroResources.scene!;
    _scene0 = r.fragmentShader();
    _scene1 = r.fragmentShader();
    _mist = CityEventHeroResources.mist!.fragmentShader();
    for (final s in [_scene0, _scene1]) {
      final images = [
        CityEventHeroResources.city!,
        CityEventHeroResources.fill!,
        CityEventHeroResources.tower!,
        CityEventHeroResources.near!,
        CityEventHeroResources.backDepth!,
        CityEventHeroResources.depth!,
        CityEventHeroResources.lights!,
        CityEventHeroResources.key!,
        CityEventHeroResources.bloom!,
        CityEventHeroResources.bloomKey!,
        CityEventHeroResources.facade!,
        CityEventHeroResources.glyphs!,
        CityEventHeroResources.guests[3],
      ];
      for (var i = 0; i < images.length; i++) {
        // The glyph sheet is read at texel centres (nearest); every map Kotlin reads linearly.
        s.setImageSampler(
          i,
          images[i],
          filterQuality: i == 11 ? FilterQuality.none : FilterQuality.low,
        );
      }
    }
    _scenePaint0.shader = _scene0;
    _scenePaint1.shader = _scene1;
    _mistPaint.shader = _mist;
    final card = g.card;
    _cardClip = RRect.fromRectAndRadius(card, Radius.circular(g.x(75)));
    final city = CityEventHeroResources.city!;
    final cover = math.max(card.width / city.width, card.height / city.height);
    final w = city.width * cover, h = city.height * cover;
    photo = Rect.fromLTWH(
      card.left + (card.width - w) / 2,
      card.top - (h - card.height) * .57,
      w,
      h,
    );
    _citySrc = Rect.fromLTWH(
      0,
      0,
      city.width.toDouble(),
      city.height.toDouble(),
    );
    _guestSrc = const Rect.fromLTWH(0, 0, 180, 180);
    _glass = [
      _pill(g.box(598, 231, 98, 98)),
      _pill(g.box(720, 230, 314, 100)),
      _pill(g.box(1059, 231, 98, 98)),
      RRect.fromRectAndRadius(
        g.box(49, 1957, 1108, 222),
        Radius.circular(g.x(48)),
      ),
      _pill(g.like),
      _pill(g.share),
      _pill(g.more),
    ];
    _viewRRect = _pill(g.view);
    _backdrop = _recordBackdrop();
    _overlay = _recordOverlay();
    _buildHeart();
    _buildChevron();
    _buildText();
  }

  final CehGeometry g;
  late final Rect photo;
  late final Rect _citySrc, _guestSrc;
  late final RRect _cardClip, _viewRRect;
  late final List<RRect> _glass;
  late final ui.FragmentShader _scene0, _scene1, _mist;
  final _scenePaint0 = Paint(), _scenePaint1 = Paint(), _mistPaint = Paint();
  late final ui.Picture _backdrop, _overlay;
  final _photoPaint = Paint()..filterQuality = FilterQuality.medium;
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _layer = Paint();
  final _sun = CehSun();
  final _clock = CehClock();
  final _led = Float64List(16);
  final _lines = Float32List(96 * 4);
  final _linePaint = Paint()
    ..strokeCap = StrokeCap.round
    ..blendMode = BlendMode.plus;
  final _plusLayer = Paint()..blendMode = BlendMode.plus;
  late final _glowLayer = Paint()
    ..blendMode = BlendMode.plus
    ..imageFilter = ui.ImageFilter.blur(
      sigmaX: 2.5,
      sigmaY: 2.5,
      tileMode: TileMode.decal,
    );
  final _heart = Path(), _chevron = Path(), _guestClip = Path();
  late final Offset _heartCenter;
  late final List<TextPainter> _digits;
  late final TextPainter _colon,
      _am,
      _pm,
      _headlineGlow,
      _headlineText,
      _date,
      _count1,
      _count2,
      _viewText;
  late final List<TextPainter> _names;

  // UI light from the fireworks and the LED spill (amount, quantised colour).
  double _lightAmount = 0;
  Color _lightColor = const Color(0xFFFFC977);

  RRect _pill(Rect r) => RRect.fromRectAndRadius(
    r,
    Radius.circular(math.min(r.width, r.height) / 2),
  );

  void dispose() {
    _scene0.dispose();
    _scene1.dispose();
    _mist.dispose();
    _backdrop.dispose();
    _overlay.dispose();
    for (final p in _owned) {
      p.dispose();
    }
  }

  // MARK: static pictures

  ui.Picture _recordBackdrop() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final card = g.card;
    // Top scrim.
    final topTo = g.y(880);
    c.drawRect(
      Rect.fromLTRB(0, card.top, g.width, topTo),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, card.top),
          Offset(0, topTo),
          const [Color(0x9E04090B), Color(0x0004090B)],
        ),
    );
    // Bottom backdrop: the photo sinks into near black.
    final from = g.y(1450), to = g.y(2376);
    const knots = [
      (1860.0, 0xFF151F20),
      (1960.0, 0xFF111718),
      (2060.0, 0xFF030F0F),
      (2160.0, 0xFF00090C),
      (2260.0, 0xFF000607),
      (2330.0, 0xFF030705),
      (2372.0, 0xFF060808),
    ];
    final colors = <Color>[const Color(0x001A282A), const Color(0xFF1A282A)];
    final stops = <double>[0, (1760 - 1450) / 926];
    for (final (y, color) in knots) {
      colors.add(Color(color));
      stops.add((y - 1450) / 926);
    }
    colors.add(const Color(0xFF060808));
    stops.add(1);
    c.drawRect(
      Rect.fromLTRB(0, from, g.width, to),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, from),
          Offset(0, to),
          colors,
          stops,
        ),
    );
    // Two warm glows, added.
    const weights = [1.0, .882, .607, .325, .135, .044, 0.0];
    for (final (cx, cy, sx, sy, color) in const [
      (407.0, 2031.0, 239.0, 205.0, 0x381101),
      (1104.0, 2084.0, 269.0, 600.0, 0x200900),
    ]) {
      final radius = 3 * g.x(sx);
      c
        ..save()
        ..translate(g.x(cx), g.y(cy))
        ..scale(1, sy / sx)
        ..drawCircle(
          Offset.zero,
          radius,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = ui.Gradient.radial(
              Offset.zero,
              radius,
              [for (final w in weights) rgb(color, w)],
              [for (var i = 0; i < 7; i++) i / 6],
            ),
        )
        ..restore();
    }
    return rec.endRecording();
  }

  /// Icons and fixed text over the glass: wordmark, top bar, the presenter card, share / more, tabs.
  ui.Picture _recordOverlay() {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final fs = g.fontScale;
    // Wordmark: Archivo with a thick round outline under the fill.
    final size = g.x(75.8);
    final outline = TextPainter(
      text: TextSpan(
        text: 'TOWNIE',
        style: TextStyle(
          fontFamily: _wordmark,
          fontSize: size,
          foreground: Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = g.x(23)
            ..strokeJoin = StrokeJoin.round
            ..color = const Color(0xFF8A9FA7),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    final fillText = TextPainter(
      text: TextSpan(
        text: 'TOWNIE',
        style: TextStyle(
          fontFamily: _wordmark,
          fontSize: size,
          color: const Color(0xFF274450),
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    paintBaseline(c, outline, g.x(63), g.y(306));
    paintBaseline(c, fillText, g.x(63), g.y(306));
    outline.dispose();
    fillText.dispose();

    _icon(c, 'gift', g.x(627), g.y(258), g.x(39), _white);
    _icon(c, 'filter', g.x(768), g.y(262), g.x(39), _white);
    _icon(c, 'search', g.x(1088), g.y(261), g.x(37), _white);
    paintBaseline(
      c,
      textPainter(
        'By date',
        _sys(14 * fs, _white, weight: FontWeight.w500, kerning: .15 * fs),
      ),
      g.x(832),
      g.y(295),
    );

    // The presenter card's thumbnail: a crop of the photo.
    final thumb = g.box(86, 1994, 148, 148);
    c
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(thumb, Radius.circular(g.x(36))));
    final factor = 148 / 500;
    final imageRect = Rect.fromLTWH(
      thumb.left - 180 * factor * g.unit,
      thumb.top - 300 * factor * g.unit,
      850 * factor * g.unit,
      1850 * factor * g.unit,
    );
    c
      ..drawImageRect(
        CityEventHeroResources.city!,
        _citySrc,
        imageRect,
        Paint()..filterQuality = FilterQuality.medium,
      )
      ..restore();
    paintBaseline(
      c,
      textPainter(
        'Presented by',
        _sys(13.85 * fs, const Color(0xABFFFFFF), kerning: .2 * fs),
      ),
      g.x(270),
      g.y(2053),
    );
    paintBaseline(
      c,
      textPainter(
        'Dubai in Jan 2026',
        _sys(15.85 * fs, _white, weight: FontWeight.w500, kerning: .2 * fs),
      ),
      g.x(271),
      g.y(2114),
    );
    _icon(
      c,
      'chevCard',
      g.x(1070),
      g.y(2050),
      g.x(20),
      const Color(0x61FFFFFF),
    );
    _icon(c, 'share', g.x(285), g.y(2256), g.x(36), _white);
    _icon(c, 'more', g.x(409), g.y(2274), g.x(33), _white);
    _icon(c, 'home', g.x(127), g.y(2426), g.x(65), _white);
    _icon(c, 'chat', g.x(349), g.y(2429), g.x(65), _white);
    _icon(c, 'plus', g.x(568), g.y(2427), g.x(69), _white);
    _icon(c, 'bell', g.x(792), g.y(2427), g.x(65), _white);
    _icon(c, 'person', g.x(1014), g.y(2427), g.x(63), _white);
    return rec.endRecording();
  }

  void _buildHeart() {
    _heartCenter = Offset(g.x(116.5), g.y(2278));
    final u = g.unit;
    final l = _heartCenter.dx - 19.5 * u, t = _heartCenter.dy - 18 * u;
    _heart
      ..moveTo(l + 19.5 * u, t + 33 * u)
      ..cubicTo(
        l + 9 * u,
        t + 25.5 * u,
        l + 3.2 * u,
        t + 20.2 * u,
        l + 3.2 * u,
        t + 12.8 * u,
      )
      ..cubicTo(
        l + 3.2 * u,
        t + 7.6 * u,
        l + 6.8 * u,
        t + 3.2 * u,
        l + 11.8 * u,
        t + 3.2 * u,
      )
      ..cubicTo(
        l + 15 * u,
        t + 3.2 * u,
        l + 17.8 * u,
        t + 5 * u,
        l + 19.5 * u,
        t + 8 * u,
      )
      ..cubicTo(
        l + 21.2 * u,
        t + 5 * u,
        l + 24 * u,
        t + 3.2 * u,
        l + 27.2 * u,
        t + 3.2 * u,
      )
      ..cubicTo(
        l + 32.2 * u,
        t + 3.2 * u,
        l + 35.8 * u,
        t + 7.6 * u,
        l + 35.8 * u,
        t + 12.8 * u,
      )
      ..cubicTo(
        l + 35.8 * u,
        t + 20.2 * u,
        l + 30 * u,
        t + 25.5 * u,
        l + 19.5 * u,
        t + 33 * u,
      )
      ..close();
  }

  void _buildChevron() {
    // The View pill's chevron at x = 0 (it nudges sideways).
    final u = g.x(15) / 15, y = g.y(2263);
    _chevron
      ..moveTo(3.2 * u, y + 3.2 * u)
      ..lineTo(12 * u, y + 14 * u)
      ..lineTo(3.2 * u, y + 24.8 * u);
  }

  void _buildText() {
    final fs = g.fontScale;
    final title = TextStyle(
      fontFamily: _headline,
      fontSize: CehTitle.size * fs,
      color: const Color(0xE6FFFFFF),
    );
    final suffix = TextStyle(
      fontFamily: _headline,
      fontSize: CehTitle.suffix * fs,
      color: const Color(0x9EFFFFFF),
    );
    _digits = [for (var i = 0; i < 10; i++) _tp('$i', title)];
    _colon = _tp(':', title);
    _am = _tp('AM', suffix);
    _pm = _tp('PM', suffix);
    final headline = TextStyle(
      fontFamily: _headline,
      fontSize: 34.33 * fs,
      color: _white,
    );
    _headlineText = _tp('Dubai Jan 2026', headline);
    _headlineGlow = _tp(
      'Dubai Jan 2026',
      headline.copyWith(
        shadows: [Shadow(color: const Color(0xF2FFBE6E), blurRadius: 18 * fs)],
      ),
    );
    _date = _tp(
      'Thu, 9:00 AM – 17 Jan, 11:45 PM  ·  Dubai',
      _sys(15.85 * fs, const Color(0x9EFFFFFF), kerning: .24 * fs),
    );
    _names = [
      for (final n in cehNames)
        _tp(
          '$n and 17 more',
          _sys(16 * fs, const Color(0x99FFFFFF), kerning: .2 * fs),
        ),
    ];
    final pill = _sys(
      14 * fs,
      _white,
      weight: FontWeight.w500,
      kerning: .15 * fs,
    );
    _count1 = _tp('1', pill);
    _count2 = _tp('2', pill);
    _viewText = _tp(
      'View event',
      _sys(13.85 * fs, _white, weight: FontWeight.w500, kerning: .2 * fs),
    );
  }

  final _owned = <TextPainter>[];

  /// A painter this renderer owns (the shared cache may drop its painters when fonts load).
  TextPainter _tp(String text, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    _owned.add(p);
    return p;
  }

  // MARK: per frame

  void paint(Canvas canvas, CehFrame f, bool reduced) {
    _uiLight(f);
    _paintBackdrop(canvas, f);
    // Glass, tinted by the show's light.
    for (var i = 0; i < _glass.length; i++) {
      _glassAt(canvas, _glass[i], i < 3 ? 0x7C8A8A8A : 0xBF636363, 1);
    }
    canvas.drawPicture(_overlay);
    _paintGuests(canvas, f);
    _paintCopy(canvas, f, reduced);
    _paintActions(canvas, f, reduced);
  }

  void _glassAt(Canvas canvas, RRect r, int argb, double opacity) {
    _fill
      ..blendMode = BlendMode.srcOver
      ..color = Color(argb).withValues(alpha: Color(argb).a * opacity);
    canvas.drawRRect(r, _fill);
    if (_lightAmount > 0) {
      _fill.color = _lightColor.withValues(alpha: .16 * _lightAmount);
      canvas.drawRRect(r, _fill);
    }
  }

  void _uiLight(CehFrame f) {
    final fire = f.fire;
    final fade = cehClamp(f.night / CehNight.fireFade);
    var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0;
    if (fire >= 0) {
      for (var i = 0; i < 3; i++) {
        final b = CehFire.bursts[i];
        final amount =
            cehFlashAt(b, fire - b.at) + (i == 0 ? .6 * cehFlareAt(fire) : 0);
        red += (b.color >> 16 & 0xFF) * amount;
        green += (b.color >> 8 & 0xFF) * amount;
        blue += (b.color & 0xFF) * amount;
        weight += amount;
      }
    }
    cehLedAt(f.show, _led);
    final spill = _led[11] * .35;
    red += 255 * spill;
    green += .78 * 255 * spill;
    blue += .45 * 255 * spill;
    weight += spill;
    _lightAmount =
        (math.min(1.0, (cehFireLight(fire) + spill) * fade) * 64)
            .roundToDouble() /
        64;
    if (weight > 0) {
      int q(double v) => math.min(255, (v / weight / 32).round() * 32);
      _lightColor = Color.fromARGB(255, q(red), q(green), q(blue));
    } else {
      _lightColor = const Color(0xFFFFC977);
    }
  }

  double _sceneOpacity(CehFrame f) {
    final camX = f.camX * CehSpace.ampX, camY = f.camY * CehSpace.ampY;
    final show = f.show >= 0 && f.show < cehShowEnd ? 1.0 : 0.0;
    final amount = math.max(
      math.max(
        math.max(f.day, f.night),
        math.max(camX.abs() / CehSpace.ampX, camY.abs() / CehSpace.ampY),
      ),
      math.max(f.camZ, show),
    );
    return cehClamp(amount / .02) * f.still;
  }

  double _tipX = 0, _tipY = 0, _tipScale = 1;
  int _slot = 0;

  /// The spire's tip on screen ([_tipX], [_tipY]) and the tower layer's scale ([_tipScale]).
  void _tip(CehFrame f) {
    final camX = f.camX * CehSpace.ampX, camY = f.camY * CehSpace.ampY;
    final zoom =
        f.camZ * CehSpace.dolly +
        camX.abs() * CehSpace.coverX +
        camY.abs() * CehSpace.coverY;
    final scale = 1 + zoom * CehSpace.tower;
    final px =
        CehSpace.focusX +
        (CehTower.tipX - CehSpace.focusX) * scale +
        camX * CehSpace.tower;
    final py =
        CehSpace.focusY +
        (CehTower.tipY - CehSpace.focusY) * scale +
        camY * CehSpace.tower;
    final cover = photo.width / 850;
    _tipX = photo.left + px * cover;
    _tipY = photo.top + py * cover;
    _tipScale = scale;
  }

  void _put(ui.FragmentShader s, double v) => s.setFloat(_slot++, v);

  void _paintBackdrop(Canvas canvas, CehFrame f) {
    canvas
      ..save()
      ..clipRRect(_cardClip)
      ..drawImageRect(
        CityEventHeroResources.city!,
        _citySrc,
        photo,
        _photoPaint,
      );
    final opacity = _sceneOpacity(f);
    if (opacity > 0) {
      _setScene(_scene0, f, 0, opacity);
      canvas.drawRect(photo, _scenePaint0);
    }
    if (f.title > .001) {
      _paintHourTitle(canvas, f);
      if (opacity > 0) {
        _setScene(_scene1, f, 1, opacity);
        canvas.drawRect(photo, _scenePaint1);
      }
    }
    _paintFireworks(canvas, f);
    final mist = .15 * f.mist * (1 - math.min(1.0, f.night / CehNight.grade));
    if (mist > 0) {
      _mist
        ..setFloat(0, f.drift * 22)
        ..setFloat(1, mist)
        ..setFloat(2, .8)
        ..setFloat(3, .9)
        ..setFloat(4, .93);
      canvas
        ..save()
        ..translate(0, g.y(181) - 181 * g.unit)
        ..scale(g.unit)
        ..drawRect(const Rect.fromLTWH(0, 181, 1206, 1000), _mistPaint)
        ..restore();
    }
    canvas
      ..drawPicture(_backdrop)
      ..restore();
  }

  void _setScene(ui.FragmentShader s, CehFrame f, double mode, double alpha) {
    final camX = f.camX * CehSpace.ampX, camY = f.camY * CehSpace.ampY;
    _tip(f);
    final tipX = _tipX, tipY = _tipY;
    final fire = f.fire;
    final fireOpacity = math.min(1.0, f.night / CehNight.fireFade);
    final unit = g.unit * _tipScale;
    _sun.at(f.day);
    cehLedAt(f.show, _led);
    _slot = 0;
    _put(s, photo.left);
    _put(s, photo.top);
    _put(s, photo.width / 850);
    _put(s, camX);
    _put(s, camY);
    _put(s, f.camZ);
    _put(s, _sun.azimuth);
    _put(s, _sun.elevation);
    _put(s, _sun.amount * (1 - math.min(1.0, f.night / CehNight.grade)));
    _put(s, 0);
    for (final b in CehFire.bursts) {
      _put(s, tipX + b.dx * unit);
      _put(s, tipY + b.dy * unit);
      _put(s, fire >= 0 ? cehFlashAt(b, fire - b.at) * fireOpacity : 0);
    }
    for (final b in CehFire.bursts) {
      _put(s, (b.color >> 16 & 0xFF) / 255);
      _put(s, (b.color >> 8 & 0xFF) / 255);
      _put(s, (b.color & 0xFF) / 255);
    }
    for (final b in CehFire.bursts) {
      _put(s, fire >= 0 && fire > b.at ? fire - b.at : -1);
    }
    _put(s, tipX);
    _put(s, tipY);
    _put(s, fire >= 0 ? cehFlareAt(fire) * fireOpacity : 0);
    _put(s, _led[0] * fireOpacity);
    for (var k = 1; k < 13; k++) {
      _put(s, _led[k]);
    }
    _put(s, fireOpacity);
    _put(s, 0);
    _put(s, 0);
    _put(s, f.drift);
    _put(s, f.night);
    _put(s, mode);
    _put(s, alpha);
  }

  void _paintHourTitle(Canvas canvas, CehFrame f) {
    _clock.at(f.day, f.night);
    final camX = f.camX * CehSpace.ampX, camY = f.camY * CehSpace.ampY;
    final cover = photo.width / 850;
    final cx = photo.left + CehLed.mid * cover + camX * CehSpace.title * cover;
    final base = g.y(CehTitle.base) + camY * CehSpace.title * cover;
    final fs = g.fontScale;
    final sep = CehTitle.sep * fs;
    var digit = 0.0;
    for (final p in _digits) {
      digit = math.max(digit, p.width);
    }
    final layered = f.title < .999;
    if (layered) {
      _layer.color = Color.fromRGBO(255, 255, 255, f.title);
      canvas.saveLayer(null, _layer);
    }
    final h1 = _clock.hour % 10,
        m10 = _clock.minute ~/ 10,
        m1 = _clock.minute % 10;
    paintBaseline(
      canvas,
      _digits[h1],
      cx - sep - digit + (digit - _digits[h1].width) / 2,
      base,
    );
    if (_clock.hour >= 10)
      paintBaseline(
        canvas,
        _digits[1],
        cx - sep - 2 * digit + (digit - _digits[1].width) / 2,
        base,
      );
    paintBaseline(canvas, _colon, cx - _colon.width / 2, base);
    paintBaseline(
      canvas,
      _digits[m10],
      cx + sep + (digit - _digits[m10].width) / 2,
      base,
    );
    paintBaseline(
      canvas,
      _digits[m1],
      cx + sep + digit + (digit - _digits[m1].width) / 2,
      base,
    );
    paintBaseline(
      canvas,
      _clock.pm ? _pm : _am,
      cx + sep + 2 * digit + 6 * fs,
      base,
    );
    if (layered) canvas.restore();
  }

  // MARK: fireworks

  void _paintFireworks(Canvas canvas, CehFrame f) {
    final fire = f.fire;
    if (fire < 0 || fire >= CehFire.end || f.night < .01) return;
    final fade = cehClamp(f.night / CehNight.fireFade);
    _tip(f);
    final tipX = _tipX, tipY = _tipY;
    final unit = g.unit * _tipScale;
    final bounds = g.card;
    canvas.saveLayer(bounds, _plusLayer);
    // Pass 0: the glows sharp, pass 1: their shadow (Swift strokes them with a 5 pt shadow), pass 2: cores.
    for (var pass = 0; pass < 3; pass++) {
      if (pass == 1) canvas.saveLayer(bounds, _glowLayer);
      final core = pass == 2;
      for (var bi = 0; bi < 3; bi++) {
        final b = CehFire.bursts[bi];
        final age = fire - b.at;
        if (age <= 0) continue;
        final cp = cehClamp(age / b.life);
        final color = cp < .25
            ? _gammaMix(b.hot, b.color, cp / .25)
            : _gammaMix(b.color, b.ember, (cp - .25) / .75);
        final glowIn = cehSegment(age, .08, .23),
            coreIn = cehSegment(age, 0, .08);
        for (var bucket = 0; bucket < 3; bucket++) {
          final n = _sparkLines(bi, b, age, bucket, core, tipX, tipY, unit);
          if (n == 0) continue;
          final alpha = core
              ? const [1.0, .8, .6][bucket] * coreIn
              : const [.38, .26, .18][bucket] * glowIn;
          _linePaint
            ..color = color.withValues(alpha: alpha * fade)
            ..strokeWidth =
                (core
                    ? const [3.4, 2.8, 2.2][bucket]
                    : const [12.0, 9.0, 7.0][bucket]) *
                unit;
          canvas.drawRawPoints(
            ui.PointMode.lines,
            Float32List.sublistView(_lines, 0, n * 4),
            _linePaint,
          );
        }
      }
      // The rising shells of the second and third bursts.
      var n = 0;
      for (final b in CehFire.bursts) {
        if (b.launchDx == 0 && b.launchDy == 0) continue;
        final shell = fire - (b.at - CehFire.rise);
        if (shell <= 0 || shell >= CehFire.rise) continue;
        final head = cehShellLeft(shell);
        final tail = cehShellLeft(math.max(0, shell - (core ? .02 : .1)));
        _lines[n * 4] = tipX + (b.dx + b.launchDx * tail) * unit;
        _lines[n * 4 + 1] = tipY + (b.dy + b.launchDy * tail) * unit;
        _lines[n * 4 + 2] = tipX + (b.dx + b.launchDx * head) * unit;
        _lines[n * 4 + 3] = tipY + (b.dy + b.launchDy * head) * unit;
        n++;
      }
      if (n > 0) {
        _linePaint
          ..color = Color(
            0xFF000000 | CehFire.bursts[0].hot,
          ).withValues(alpha: (core ? 1 : .38) * fade)
          ..strokeWidth = (core ? 3.2 : 12) * unit;
        canvas.drawRawPoints(
          ui.PointMode.lines,
          Float32List.sublistView(_lines, 0, n * 4),
          _linePaint,
        );
      }
      if (pass == 1) canvas.restore();
    }
    canvas.restore();
  }

  /// Writes the segments of burst [bi]'s sparks in [bucket] into [_lines]; returns how many.
  int _sparkLines(
    int bi,
    CehBurst b,
    double age,
    int bucket,
    bool core,
    double tipX,
    double tipY,
    double unit,
  ) {
    var n = 0;
    for (var spark = 0; spark < b.count; spark++) {
      final life = b.life * (.75 + .35 * cehHash3(bi, spark, 1));
      if (age >= life) continue;
      final remaining = 1 - age / life;
      final crackle = age / life > 1 - b.crackle;
      final mine = remaining > .5 ? 0 : (!crackle ? 1 : 2);
      if (mine != bucket) continue;
      if (crackle && cehHash3(bi, spark, 10 + (age * 30).floor()) > .55)
        continue;
      final slot = (spark + .6 * (cehHash3(bi, spark, 0) - .5)) / b.count;
      final speedFactor = .8 + .3 * cehHash3(bi, spark, 2);
      double angle, speed;
      if (b.spread > 0) {
        final side = 2 * slot - 1;
        angle = -math.pi / 2 + b.spread * side;
        speed = b.speed * speedFactor * (1 - b.upSlow * (1 - side.abs()));
      } else {
        final depth = 2 * cehHash3(bi, spark, 3) - 1;
        angle = 2 * math.pi * slot;
        speed = b.speed * speedFactor * math.sqrt(1 - depth * depth);
      }
      final ca = math.cos(angle), sa = math.sin(angle);
      final ox = tipX + (b.dx + ca * 30) * unit,
          oy = tipY + (b.dy + sa * 30) * unit;
      final from = math.max(0.0, age - b.trail * (core ? .4 : 1));
      for (var e = 0; e < 2; e++) {
        final at = e == 0 ? from : age;
        final drag = 1 - math.exp(-b.drag * at);
        final range = speed * drag / b.drag;
        final x = ca * range;
        final y =
            sa * range + b.gravity * (at / b.drag - drag / (b.drag * b.drag));
        _lines[n * 4 + e * 2] = ox + x * unit;
        _lines[n * 4 + e * 2 + 1] = oy + y * unit;
      }
      n++;
    }
    return n;
  }

  static Color _gammaMix(int a, int b, double p) {
    double ch(int shift) {
      final x = math.pow((a >> shift & 0xFF) / 255, 2.2),
          y = math.pow((b >> shift & 0xFF) / 255, 2.2);
      return math.pow(math.max(0.0, x + (y - x) * p), 1 / 2.2).toDouble();
    }

    return Color.from(alpha: 1, red: ch(16), green: ch(8), blue: ch(0));
  }

  // MARK: guests and copy

  void _paintGuests(Canvas canvas, CehFrame f) {
    final ring = g.x(6);
    for (var gi = 0; gi < 7; gi++) {
      final guest = cehGuests[gi];
      final slot = cehSlotOfGuest[gi];
      final fan = f.fan[slot], spot = f.spot[slot];
      final target = cehFannedSlots[slot];
      final flight = cehFlight(fan);
      final cx = g.x(guest.cx + (target.cx - guest.cx) * fan);
      final cy =
          g.y(guest.cy + (target.cy - guest.cy) * fan) -
          g.x(14 * flight + 18 * spot);
      final scale = 1 + .03 * flight + .07 * spot;
      final d = g.x(guest.d);
      final opacity = f.guestOpacity;
      if (opacity <= .001) continue;
      canvas
        ..save()
        ..translate(cx, cy)
        ..rotate(target.rotation * fan * math.pi / 180)
        ..scale(scale);
      final layered = opacity < .999;
      final circle = Rect.fromCircle(center: Offset.zero, radius: d / 2);
      if (layered) {
        _layer.color = Color.fromRGBO(255, 255, 255, opacity);
        canvas.saveLayer(circle.inflate(2), _layer);
      }
      _guestClip
        ..reset()
        ..addOval(circle);
      canvas
        ..save()
        ..clipPath(_guestClip)
        ..drawImageRect(
          CityEventHeroResources.guests[guest.img],
          _guestSrc,
          circle,
          _photoPaint,
        )
        ..restore();
      _stroke
        ..strokeWidth = ring
        ..color = _white;
      canvas.drawCircle(Offset.zero, (d - ring) / 2, _stroke);
      if (_lightAmount > .0001) {
        _stroke.color = _lightColor.withValues(alpha: .85 * _lightAmount);
        canvas.drawCircle(Offset.zero, (d - ring) / 2, _stroke);
      }
      if (layered) canvas.restore();
      canvas.restore();
    }
  }

  /// [painter] at [opacity] (a layer only between 0 and 1).
  void _faded(
    Canvas canvas,
    TextPainter painter,
    double x,
    double base,
    double opacity, {
    double anchor = 0,
  }) {
    if (opacity <= .001) return;
    if (opacity >= .999) {
      paintBaseline(canvas, painter, x, base, anchor: anchor);
      return;
    }
    _layer.color = Color.fromRGBO(255, 255, 255, opacity);
    canvas.saveLayer(null, _layer);
    paintBaseline(canvas, painter, x, base, anchor: anchor);
    canvas.restore();
  }

  void _paintCopy(Canvas canvas, CehFrame f, bool reduced) {
    final rise = reduced ? 0.0 : g.x(26);
    final p = f.nameProgress;
    final x = g.x(609), base = g.y(1692);
    if (f.nameFrom == f.nameTo) {
      paintBaseline(canvas, _names[f.nameFrom], x, base, anchor: .5);
    } else {
      _faded(canvas, _names[f.nameFrom], x, base - rise * p, 1 - p, anchor: .5);
      _faded(canvas, _names[f.nameTo], x, base + rise * (1 - p), p, anchor: .5);
    }
    final glow = cehFireLight(f.fire) * cehClamp(f.night / CehNight.fireFade);
    if (glow > .004)
      _faded(canvas, _headlineGlow, g.x(605), g.y(1803), glow, anchor: .5);
    paintBaseline(canvas, _headlineText, g.x(605), g.y(1803), anchor: .5);
    paintBaseline(canvas, _date, g.x(609), g.y(1895), anchor: .5);
  }

  void _paintActions(Canvas canvas, CehFrame f, bool reduced) {
    // Like: the ring, then the heart popping about its centre.
    final c = _heartCenter;
    if (!reduced && f.ring > 0 && f.ring < 1) {
      _stroke
        ..strokeWidth = g.x(3.5 * (1 - f.ring))
        ..color = _white.withValues(alpha: .9 * (1 - f.ring));
      canvas.drawCircle(c, g.x(19.5 * (.9 + f.ring)), _stroke);
    }
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..scale(f.pop)
      ..translate(-c.dx, -c.dy);
    _stroke
      ..strokeWidth = 4.4 * g.unit
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _white;
    canvas.drawPath(_heart, _stroke);
    if (f.like > .001) {
      _fill
        ..blendMode = BlendMode.srcOver
        ..color = _white.withValues(alpha: f.like);
      _stroke.color = _fill.color;
      canvas
        ..drawPath(_heart, _fill)
        ..drawPath(_heart, _stroke);
    }
    canvas.restore();
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;

    // The like count rolls from 1 to 2.
    final countRise = reduced ? 0.0 : g.x(22);
    final p = f.count;
    canvas
      ..save()
      ..clipRect(Rect.fromLTRB(g.x(143), g.y(2246), g.x(209), g.y(2309)));
    _faded(canvas, _count1, g.x(160), g.y(2292) - countRise * p, 1 - p);
    _faded(canvas, _count2, g.x(160), g.y(2292) + countRise * (1 - p), p);
    canvas.restore();

    // View event: pressed scale, the highlight sweep, the chevron's nudge.
    final view = _viewRRect.outerRect;
    final scale = reduced ? 1.0 : 1 - .03 * f.press;
    final opacity = reduced ? 1 - .3 * f.press : 1.0;
    canvas
      ..save()
      ..translate(view.center.dx, view.center.dy)
      ..scale(scale)
      ..translate(-view.center.dx, -view.center.dy);
    final layered = opacity < .999;
    if (layered) {
      _layer.color = Color.fromRGBO(255, 255, 255, opacity);
      canvas.saveLayer(view.inflate(2), _layer);
    }
    _glassAt(canvas, _viewRRect, 0xBF636363, 1);
    if (!reduced && f.sweep > 0 && f.sweep < 1) {
      final band = g.x(110);
      final x = view.left - 1.05 * band + (view.width + 1.65 * band) * f.sweep;
      final slope = math.tan(20 * math.pi / 180);
      _fill.shader = ui.Gradient.linear(
        Offset(x, view.top),
        Offset(x + band, view.top + band * slope),
        const [
          Color(0x00FFFFFF),
          Color(0x14FFFFFF),
          Color(0x4DFFFFFF),
          Color(0x14FFFFFF),
          Color(0x00FFFFFF),
        ],
        const [0, .3, .5, .7, 1],
      );
      canvas.drawRRect(_viewRRect, _fill);
      _fill.shader = null;
    }
    paintBaseline(canvas, _viewText, g.x(835), g.y(2292));
    _stroke
      ..strokeWidth = 4 * g.x(15) / 15
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xA3FFFFFF);
    canvas
      ..save()
      ..translate(g.x(1090) + g.x(10) * f.chevron, 0)
      ..drawPath(_chevron, _stroke)
      ..restore();
    _stroke
      ..strokeCap = StrokeCap.butt
      ..strokeJoin = StrokeJoin.miter;
    if (layered) canvas.restore();
    canvas.restore();
  }
}

/// The block's line icons (CityEventHeroIcons), drawn into the static overlay.
void _icon(
  Canvas c,
  String name,
  double x,
  double y,
  double size,
  Color color,
) {
  final fill = Paint()..color = color;
  Paint stroke(double w) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  void line(
    double x1,
    double y1,
    double x2,
    double y2,
    double w, {
    StrokeCap cap = StrokeCap.round,
  }) => c.drawLine(Offset(x1, y1), Offset(x2, y2), stroke(w)..strokeCap = cap);
  const deg = math.pi / 180;
  switch (name) {
    case 'gift':
      final u = size / 39;
      final s = stroke(4.8 * u);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 3 * u, y + 9 * u, 33 * u, 9 * u),
          Radius.circular(3 * u),
        ),
        s,
      );
      c.drawPath(
        Path()
          ..moveTo(x + 6.5 * u, y + 18 * u)
          ..lineTo(x + 6.5 * u, y + 33.5 * u)
          ..arcTo(
            Rect.fromLTRB(
              x + 6.5 * u,
              y + 29.5 * u,
              x + 14.5 * u,
              y + 37.5 * u,
            ),
            180 * deg,
            -90 * deg,
            false,
          )
          ..lineTo(x + 28.5 * u, y + 37.5 * u)
          ..arcTo(
            Rect.fromLTRB(
              x + 24.5 * u,
              y + 29.5 * u,
              x + 32.5 * u,
              y + 37.5 * u,
            ),
            90 * deg,
            -90 * deg,
            false,
          )
          ..lineTo(x + 32.5 * u, y + 18 * u),
        s,
      );
      line(
        x + 19.5 * u,
        y + 9 * u,
        x + 19.5 * u,
        y + 37.5 * u,
        4.8 * u,
        cap: StrokeCap.butt,
      );
      c
        ..drawCircle(Offset(x + 15.2 * u, y + 2.6 * u), 1.6 * u, fill)
        ..drawCircle(Offset(x + 23.8 * u, y + 2.6 * u), 1.6 * u, fill);
    case 'filter':
      final u = size / 39;
      line(x + 18 * u, y + 7.3 * u, x + 37 * u, y + 7.3 * u, 5 * u);
      c.drawCircle(Offset(x + 10.2 * u, y + 7.5 * u), 5.2 * u, stroke(4.6 * u));
      line(x + 2 * u, y + 28.3 * u, x + 19.5 * u, y + 28.3 * u, 5 * u);
      c.drawCircle(
        Offset(x + 28.7 * u, y + 28.2 * u),
        5.2 * u,
        stroke(4.6 * u),
      );
    case 'search':
      final u = size / 37;
      c.drawCircle(
        Offset(x + 14.8 * u, y + 14.8 * u),
        12.9 * u,
        stroke(4.6 * u),
      );
      line(x + 24.4 * u, y + 24.4 * u, x + 34.2 * u, y + 34.2 * u, 4.8 * u);
    case 'share':
      final u = size / 36;
      final s = stroke(4.6 * u);
      c.drawPath(
        Path()
          ..moveTo(x + 3 * u, y + 22 * u)
          ..lineTo(x + 3 * u, y + 31.5 * u)
          ..arcTo(
            Rect.fromLTRB(x + 3 * u, y + 26.5 * u, x + 13 * u, y + 36.5 * u),
            180 * deg,
            -90 * deg,
            false,
          )
          ..lineTo(x + 28 * u, y + 36.5 * u)
          ..arcTo(
            Rect.fromLTRB(x + 23 * u, y + 26.5 * u, x + 33 * u, y + 36.5 * u),
            90 * deg,
            -90 * deg,
            false,
          )
          ..lineTo(x + 33 * u, y + 22 * u),
        s,
      );
      line(x + 18 * u, y + 24 * u, x + 18 * u, y + 3.5 * u, 4.6 * u);
      c.drawPath(
        Path()
          ..moveTo(x + 9.5 * u, y + 11.5 * u)
          ..lineTo(x + 18 * u, y + 3.2 * u)
          ..lineTo(x + 26.5 * u, y + 11.5 * u),
        s,
      );
    case 'more':
      final u = size / 33;
      for (final cx in const [3.5, 16.5, 29.5]) {
        c.drawCircle(Offset(x + cx * u, y + 3.5 * u), 3.5 * u, fill);
      }
    case 'chevCard':
      final u = size / 20;
      c.drawPath(
        Path()
          ..moveTo(x + 3.2 * u, y + 3.2 * u)
          ..lineTo(x + 16 * u, y + 18 * u)
          ..lineTo(x + 3.2 * u, y + 32.8 * u),
        stroke(4 * u),
      );
    case 'home':
      final u = size / 65;
      c.drawPath(
        Path()
          ..moveTo(x + 32.5 * u, y)
          ..cubicTo(
            x + 34.4 * u,
            y,
            x + 36 * u,
            y + .7 * u,
            x + 37.5 * u,
            y + 1.9 * u,
          )
          ..lineTo(x + 61 * u, y + 20.5 * u)
          ..cubicTo(
            x + 63.3 * u,
            y + 22.3 * u,
            x + 64.8 * u,
            y + 25 * u,
            x + 64.8 * u,
            y + 28 * u,
          )
          ..lineTo(x + 64.8 * u, y + 54.5 * u)
          ..cubicTo(
            x + 64.8 * u,
            y + 62.6 * u,
            x + 59.5 * u,
            y + 68.6 * u,
            x + 52 * u,
            y + 68.6 * u,
          )
          ..lineTo(x + 13 * u, y + 68.6 * u)
          ..cubicTo(
            x + 5.6 * u,
            y + 68.6 * u,
            x + .2 * u,
            y + 62.6 * u,
            x + .2 * u,
            y + 54.5 * u,
          )
          ..lineTo(x + .2 * u, y + 28 * u)
          ..cubicTo(
            x + .2 * u,
            y + 25 * u,
            x + 1.7 * u,
            y + 22.3 * u,
            x + 4 * u,
            y + 20.5 * u,
          )
          ..lineTo(x + 27.5 * u, y + 1.9 * u)
          ..cubicTo(x + 29 * u, y + .7 * u, x + 30.6 * u, y, x + 32.5 * u, y)
          ..close(),
        fill,
      );
      c.drawPath(
        Path()
          ..moveTo(x + 21.8 * u, y + 38.8 * u)
          ..quadraticBezierTo(
            x + 32.5 * u,
            y + 47.5 * u,
            x + 43.2 * u,
            y + 38.8 * u,
          ),
        Paint()
          ..color = const Color(0xFF000000)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5.2 * u
          ..strokeCap = StrokeCap.round,
      );
    case 'chat':
      final u = size / 65;
      c.drawPath(
        Path()
          ..moveTo(x + 32.5 * u, y + 2.4 * u)
          ..cubicTo(
            x + 49.8 * u,
            y + 2.4 * u,
            x + 62.6 * u,
            y + 15.2 * u,
            x + 62.6 * u,
            y + 32.5 * u,
          )
          ..cubicTo(
            x + 62.6 * u,
            y + 49.8 * u,
            x + 49.8 * u,
            y + 62.6 * u,
            x + 32.5 * u,
            y + 62.6 * u,
          )
          ..lineTo(x + 13.5 * u, y + 62.6 * u)
          ..cubicTo(
            x + 7 * u,
            y + 62.6 * u,
            x + 2.4 * u,
            y + 58 * u,
            x + 2.4 * u,
            y + 51.5 * u,
          )
          ..lineTo(x + 2.4 * u, y + 32.5 * u)
          ..cubicTo(
            x + 2.4 * u,
            y + 15.2 * u,
            x + 15.2 * u,
            y + 2.4 * u,
            x + 32.5 * u,
            y + 2.4 * u,
          )
          ..close(),
        stroke(5 * u),
      );
      c
        ..drawCircle(Offset(x + 23.7 * u, y + 32 * u), 3.3 * u, fill)
        ..drawCircle(Offset(x + 41.2 * u, y + 32 * u), 3.3 * u, fill);
    case 'plus':
      final u = size / 69;
      c.drawCircle(Offset(x + 34.5 * u, y + 34.5 * u), 31.6 * u, stroke(5 * u));
      line(x + 34.5 * u, y + 22.5 * u, x + 34.5 * u, y + 46.5 * u, 5 * u);
      line(x + 22.5 * u, y + 34.5 * u, x + 46.5 * u, y + 34.5 * u, 5 * u);
    case 'bell':
      final u = size / 65;
      c.drawPath(
        Path()
          ..moveTo(x + 2.4 * u, y + 51.5 * u)
          ..lineTo(x + 6 * u, y + 40.5 * u)
          ..lineTo(x + 6 * u, y + 29 * u)
          ..arcTo(
            Rect.fromLTRB(x + 6 * u, y + 2.5 * u, x + 59 * u, y + 55.5 * u),
            math.pi,
            math.pi,
            false,
          )
          ..lineTo(x + 59 * u, y + 40.5 * u)
          ..lineTo(x + 62.6 * u, y + 51.5 * u)
          ..close(),
        stroke(5 * u),
      );
      c.drawPath(
        Path()..arcTo(
          Rect.fromLTRB(x + 20.5 * u, y + 44 * u, x + 44.5 * u, y + 67 * u),
          0,
          math.pi,
          true,
        ),
        stroke(5 * u),
      );
    case 'person':
      final u = size / 63;
      c.drawCircle(Offset(x + 31.5 * u, y + 16.3 * u), 13.8 * u, stroke(5 * u));
      c.drawPath(
        Path()
          ..moveTo(x + 3.4 * u, y + 62.6 * u)
          ..arcToPoint(
            Offset(x + 59.6 * u, y + 62.6 * u),
            radius: Radius.elliptical(28.2 * u, 21.5 * u),
          ),
        stroke(5 * u),
      );
  }
}
