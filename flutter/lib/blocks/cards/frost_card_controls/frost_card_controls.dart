import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = FrostCardControlsMotion;

const _regular = 'FrostCardControlsInterRegular';
const _medium = 'FrostCardControlsInterMedium';
const _semi = 'FrostCardControlsInterSemiBold';
const _bold = 'FrostCardControlsInterBold';
const _poppins = 'FrostCardControlsPoppinsSemiBold';
const _noKern = [
  ui.FontFeature.disable('kern'),
  ui.FontFeature.disable('liga'),
];

const _refW = 402.0;
const _card = Rect.fromLTWH(41.5, 182.2, 321.2, 207.6);
const _cardRadius = 14.0;
const _tileXs = [20.8, 149.1, 277.5];
const _tileY = 567.2, _tileW = 106.5, _tileH = 89.0, _tileRadius = 16.0;
const _iconY = 599.0, _labelY = 631.7;
const _wallet = Rect.fromLTWH(20.8, 487.5, 363.2, 57.9);
const _tx = Rect.fromLTWH(20.8, 678, 363.2, 220);
const _ink = 0x111114, _blue = 0x2B3BE0, _bg = 0xF2F2F7, _button = 0x1C1C1F;
const _brandA = 0xFF4E1A, _brandB = 0xFF6E2B;
const _tiles = ['Freeze', 'Reissue', 'Discard'];

/// Ink widths of the labels the source centres (CoreText image bounds, which Skia's measureText
/// returns there); Flutter only measures advances.
const _inkWidth = {
  'ARIVA@100': 301.1,
  'Set limit': 61.1328125,
  'Swipe or tap to see details': 193.742431640625,
  'Add to Wallet': 129.21875,
  'Freeze': 48.1494140625,
  'Reissue': 55.39306640625,
  'Discard': 53.56201171875,
  'Unfreeze': 65.3759765625,
  'Frozen': 38.666015625,
};

/// The ice shader, loaded once.
abstract final class FrostCardControlsResources {
  static ui.FragmentProgram? program;
  static Future<void>? _loading;
  static bool get ready => program != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      'lib/blocks/cards/frost_card_controls/frost.frag',
    );
  }
}

/// A bank card screen: Freeze grows ice over the card from a corner, Unfreeze melts it in wet
/// patches, Discard cuts the card into strips that fall away and drops a new one in with a shine.
/// Tap the card to freeze it from the finger, drag it to tilt it, Reissue sends it off. The
/// native versions' sound cues are not played here (no audio in this app); their haptics are.
class FrostCardControls extends StatefulWidget {
  const FrostCardControls({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [FrostCardControlsMotion.loop]).
  final double? previewTime;

  @override
  State<FrostCardControls> createState() => _FrostCardControlsState();
}

class _FrostCardControlsState extends State<FrostCardControls>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = FrostCardFrame();
  final restFrame = FrostCardFrame();
  final icedFrame = FrostCardFrame();
  final driver = FrostCardDriver();
  final _restDriver = FrostCardDriver();
  final _repaint = ValueNotifier(0);
  late final _painter = _FrostCardControlsPainter(this, _repaint);

  double _clock = 0;
  // Reduce Motion: a 0.22 s cross-fade to the iced card.
  double iced = 0, _iceFrom = 0, _iceAim = 0, _fadeStart = -10;
  bool get fading => _clock - _fadeStart < .22;

  int? _pointer;
  Offset _start = Offset.zero;
  int _target = 0;
  bool _moved = false;

  bool get _auto => widget.autoPlay && !reducedMotion;
  double get scale => context.size == null ? 1 : context.size!.width / _refW;

  @override
  void initState() {
    super.initState();
    _M.frameAt(0, restFrame);
    _M.frameAt(3, icedFrame);
    _sync();
    if (!FrostCardControlsResources.ready) {
      FrostCardControlsResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _FrostCardControlsPainter.drop();
    _repaint.value++;
  }

  void _sync() {
    final preview = widget.previewTime;
    if (preview != null) {
      final t = preview % _M.loop;
      _M.frameAt(t, frame);
      driver
        ..t = t
        ..amb = t % _M.loop;
    } else {
      _M.liveFrame(driver, _clock, frame);
    }
  }

  @override
  void didUpdateWidget(FrostCardControls old) {
    super.didUpdateWidget(old);
    _sync();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    iced = _iceFrom = _iceAim = 0;
    _repaint.value++;
  }

  @override
  bool get moving => widget.previewTime == null && (!reducedMotion || fading);

  @override
  void onTick(double now, double dt) {
    final step = math.min(dt, .05);
    _clock += step;
    if (reducedMotion) {
      final p = _M.clamp01((_clock - _fadeStart) / .22);
      final eased = p < .5 ? 2 * p * p : 1 - math.pow(-2 * p + 2, 2) / 2;
      iced = _M.mix(_iceFrom, _iceAim, eased.toDouble());
    } else {
      _M.stepDriver(driver, step, _clock, _auto);
      _M.liveFrame(driver, _clock, frame);
    }
    _repaint.value++;
  }

  void _crossfade() {
    _iceFrom = iced;
    _iceAim = iced > .5 ? 0 : 1;
    _fadeStart = _clock;
    wake();
  }

  void _cue(int kind) {
    if (kind == 3) {
      HapticFeedback.heavyImpact();
    } else if (kind == 1) {
      HapticFeedback.mediumImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    final s = scale;
    _start = e.localPosition / s;
    _moved = false;
    _target = 0;
    if (_card.contains(_start) &&
        _start.dx > _card.left &&
        _start.dy > _card.top) {
      _target = 1;
    } else if (_start.dy > _tileY && _start.dy < _tileY + _tileH) {
      for (var i = 0; i < 3; i++) {
        if (_start.dx > _tileXs[i] && _start.dx < _tileXs[i] + _tileW) {
          _target = i + 2;
        }
      }
    }
    if (reducedMotion) return;
    _M.takeOver(driver, _clock);
    if (_target >= 2) driver.pressAim[_target - 2] = 1;
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || reducedMotion) return;
    driver.last = _clock;
    final d = e.localPosition - _start * scale;
    if (d.distance > 8) _moved = true;
    if (_target == 1 && _moved) {
      driver
        ..aimX = (d.dx / 120).clamp(-1.0, 1.0)
        ..aimY = (d.dy / 120).clamp(-1.0, 1.0);
    }
  }

  void _end(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final tg = _target, tap = !_moved;
    _target = 0;
    for (var i = 0; i < 3; i++) {
      driver.pressAim[i] = 0;
    }
    driver
      ..aimX = 0
      ..aimY = 0
      ..last = _clock;
    if (e is PointerCancelEvent) return;
    if (reducedMotion) {
      if (tap && (tg == 1 || tg == 2)) _crossfade();
      return;
    }
    if (!tap || _clock < driver.busy) return;
    if (tg == 1 || tg == 2) {
      if (driver.frozen) {
        _M.meltNow(driver, _clock);
        _cue(0);
      } else {
        final cx = tg == 1 ? _start.dx - _card.left : 46.0;
        final cy = tg == 1 ? _start.dy - _card.top : 186.0;
        _M.freezeAt(driver, _clock, cx, cy);
        _cue(1);
      }
    } else if (tg == 3) {
      _M.reissueNow(driver, _clock);
      _cue(0);
    } else if (tg == 4) {
      _M.shredNow(driver, _clock);
      _cue(3);
    }
  }

  void _accessibilityFreeze() {
    if (widget.previewTime != null) return;
    if (reducedMotion) {
      _crossfade();
      return;
    }
    _M.takeOver(driver, _clock);
    if (driver.frozen) {
      _M.meltNow(driver, _clock);
    } else {
      _M.freezeAt(driver, _clock, 46, 186);
    }
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: rgb(_bg),
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _end,
      onPointerCancel: _end,
      child: Semantics(
        button: true,
        label:
            'Physical card ending 5371. Balance minus 3,116 dollars 58. No spending limit.',
        hint: 'Freezes the card, or unfreezes it when it is frozen.',
        onTap: _accessibilityFreeze,
        child: SizedBox.expand(child: CustomPaint(painter: _painter)),
      ),
    ),
  );
}

class _FrostCardControlsPainter extends CustomPainter {
  _FrostCardControlsPainter(this.s, Listenable repaint)
    : super(repaint: repaint);
  final _FrostCardControlsState s;

  static ui.Picture? _page;
  static ui.Image? _cardImage, _frosted;

  static void drop() {
    _page?.dispose();
    _page = null;
    _cardImage?.dispose();
    _cardImage = null;
    _frosted?.dispose();
    _frosted = null;
  }

  ui.FragmentShader? _mask, _ice;
  final _fill = Paint();
  final _image = Paint()..filterQuality = FilterQuality.medium;
  final _layer = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _shadow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14)
    ..color = const Color.fromRGBO(26, 31, 51, .16);
  final _mist = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10);
  final _matrix = Float64List(16);
  final _path = Path();
  static final _snow = ui.Gradient.linear(
    const Offset(-12, -12),
    const Offset(12, 12),
    [rgb(0x4B2BE0), rgb(0x8B46FF)],
  );
  static final _discard = ui.Gradient.linear(
    const Offset(-12, -12),
    const Offset(12, 12),
    [rgb(0x5B2BE6), rgb(0xFF6A1A)],
  );

  static TextStyle _style(String family, double size, int color) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: rgb(color),
    fontFeatures: _noKern,
  );

  static void _text(
    Canvas c,
    String text,
    double x,
    double baseline,
    String family,
    double size,
    int color,
  ) => paintBaseline(
    c,
    textPainter(text, _style(family, size, color)),
    x,
    baseline,
  );

  static ui.Image _bakeCard() {
    final w = _card.width, h = _card.height;
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)..scale(3);
    final bounds = Rect.fromLTWH(0, 0, w, h);
    final edge = RRect.fromRectAndRadius(bounds, const Radius.circular(14));
    c.save();
    c.clipRRect(edge);
    c.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, h),
          [rgb(0xF4F4F6), rgb(0xD9DADF), rgb(0xEDEEF1), rgb(0xC9CBD1)],
          [0, .4, .7, 1],
        ),
    );
    final line = Paint()..strokeWidth = .5;
    for (var y = 0.0; y < h; y += 1.6) {
      final alpha = math.max(
        0.0,
        .03 + .03 * math.sin(y * 3.7) * math.sin(y * .41),
      );
      line.color = rgb(0xFFFFFF, (alpha * 1000).roundToDouble() / 1000);
      c.drawLine(Offset(0, y), Offset(w, y), line);
    }
    c.drawRect(
      bounds,
      Paint()
        ..shader = ui.Gradient.radial(Offset(w * .42, h * .55), w * .6, [
          rgb(0xFFFFFF, .55),
          rgb(0xFFFFFF, 0),
        ]),
    );
    final size = 100 * (w + 6) / _inkWidth['ARIVA@100']!;
    c.saveLayer(bounds, Paint());
    _text(c, 'ARIVA', -3, size * .6, _poppins, size, 0xFFFFFF);
    c.drawRect(
      bounds,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(w, 60),
          [rgb(_brandA), rgb(_brandB), rgb(_brandA)],
          [0, .55, 1],
        ),
    );
    c.restore();
    _text(c, 'Physical card', 21.9, 157.3 + 5.4, _regular, 15, 0x8F9097);
    _text(c, '5371', 21.9, 177.5 + 6.1, _medium, 17, 0x26272B);
    const mx = 264.4, my = 162.8;
    c.drawCircle(
      const Offset(mx + 14, my),
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..shader = ui.Gradient.linear(
          const Offset(mx, my - 16),
          const Offset(mx + 30, my + 16),
          [rgb(0xFFB020), rgb(0xFF6A1A)],
        ),
    );
    c.drawCircle(const Offset(mx - 2, my), 11, Paint()..color = rgb(0xE5262B));
    c.restore();
    c.drawRRect(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8
        ..color = const Color(0x14000000),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync((w * 3).ceil(), (h * 3).ceil());
    picture.dispose();
    return image;
  }

  static ui.Image _bakeFrosted(ui.Image card) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    c.drawImage(
      card,
      Offset.zero,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: 21,
          sigmaY: 21,
          tileMode: TileMode.clamp,
        ),
    );
    final picture = recorder.endRecording();
    final image = picture.toImageSync(card.width, card.height);
    picture.dispose();
    return image;
  }

  static ui.Picture _bakePage() {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    _text(c, '−\$3,116.58', 41.5, 100.5, _bold, 25, _ink);
    _text(c, 'No spending limit', 41.5, 127.8, _regular, 16, _ink);
    _text(
      c,
      'Set limit',
      362.7 - _inkWidth['Set limit']!,
      127.8,
      _semi,
      16,
      _blue,
    );
    final hx = 202 - _inkWidth['Swipe or tap to see details']! / 2 + 12;
    _text(c, 'Swipe or tap to see details', hx, 432.6, _medium, 15.5, 0x7E7F86);
    c.save();
    c.translate(hx - 18, 420);
    final hand = Path()
      ..moveTo(2, 9)
      ..lineTo(2, 1.5)
      ..cubicTo(2, .4, 3.6, .4, 3.6, 1.5)
      ..lineTo(3.6, 6)
      ..lineTo(3.6, 4.6)
      ..cubicTo(3.6, 3.5, 5.2, 3.5, 5.2, 4.6)
      ..lineTo(5.2, 6.2)
      ..lineTo(5.2, 5.2)
      ..cubicTo(5.2, 4.1, 6.8, 4.1, 6.8, 5.2)
      ..lineTo(6.8, 6.6)
      ..lineTo(6.8, 6)
      ..cubicTo(6.8, 4.9, 8.4, 4.9, 8.4, 6)
      ..lineTo(8.4, 10)
      ..cubicTo(8.4, 12.6, 6.6, 14, 4.6, 14)
      ..lineTo(4, 14)
      ..cubicTo(2.6, 14, 1.8, 13.2, 1, 12)
      ..lineTo(-.6, 9.2)
      ..cubicTo(-1.2, 8.2, .2, 7.2, 1, 8.2)
      ..close();
    c.drawPath(
      hand,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..strokeJoin = StrokeJoin.round
        ..color = rgb(0x7E7F86),
    );
    c.restore();
    void round(Rect r, double radius, int color) => c.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(radius)),
      Paint()..color = rgb(color),
    );
    round(_wallet, 16, _button);
    final tx = 201 - _inkWidth['Add to Wallet']! / 2 + 18;
    final cy = _wallet.center.dy;
    _text(c, 'Add to Wallet', tx, cy + 7, _semi, 20, 0xFFFFFF);
    final ix = tx - 44;
    round(Rect.fromLTWH(ix, cy - 11, 30, 22), 4, 0xE9E2D2);
    const stripes = [0xF04E3E, 0xF9B233, 0x3DB36B, 0x3B82F6];
    for (var i = 0; i < 4; i++) {
      c.drawRect(
        Rect.fromLTWH(ix + 2, cy - 9 + i * 3.2, 26, 3.2),
        Paint()..color = rgb(stripes[i]),
      );
    }
    round(Rect.fromLTWH(ix, cy - 1, 30, 12), 3, 0xE9E2D2);
    round(_tx, 20, 0xFFFFFF);
    _text(c, 'Transactions', 41.5, 719, _bold, 22, _ink);
    _text(c, 'Nothing spent in April', 41.5, 742.8, _regular, 16, _ink);
    c.drawCircle(const Offset(340, 724), 27, Paint()..color = rgb(0xEEF0F5));
    return recorder.endRecording();
  }

  void _label(
    Canvas c,
    String copy,
    double x,
    double baseline,
    int color,
    double alpha,
  ) {
    if (alpha <= 0.001) return;
    final size = copy == 'Frozen' ? 12.0 : 15.0;
    final painter = textPainter(copy, _style(_semi, size, color));
    final ascent = painter.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    paintGroup(
      c,
      Rect.fromLTWH(
        x - 2,
        baseline - ascent - 2,
        painter.width + 4,
        painter.height + 4,
      ),
      alpha,
      () => painter.paint(c, Offset(x, baseline - ascent)),
    );
  }

  void _line(Canvas c, double x1, double y1, double x2, double y2) =>
      c.drawLine(Offset(x1, y1), Offset(x2, y2), _stroke);

  void _icon(Canvas c, int index, double x, double y, double spin) {
    c.save();
    c.translate(x, y);
    _stroke
      ..strokeWidth = 2.4
      ..shader = null;
    if (index == 0) {
      c.rotate(spin * math.pi / 180);
      _stroke.shader = _snow;
      for (var k = 0; k < 6; k++) {
        c.save();
        c.rotate(k * math.pi / 3);
        _line(c, 0, 0, 0, -12);
        _line(c, 0, -7.5, -3.6, -10.6);
        _line(c, 0, -7.5, 3.6, -10.6);
        c.restore();
      }
    } else if (index == 1) {
      for (final (from, color) in const [(200.0, 0xFF6A1A), (20.0, 0x5B2BE6)]) {
        _stroke.color = rgb(color);
        c.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: 11),
          from * math.pi / 180,
          130 * math.pi / 180,
          false,
          _stroke,
        );
      }
      _stroke.color = rgb(0xFF6A1A);
      _path
        ..reset()
        ..moveTo(6.5, -12.5)
        ..lineTo(10.5, -8)
        ..lineTo(4.5, -6.5);
      c.drawPath(_path, _stroke);
      _stroke.color = rgb(0x5B2BE6);
      _path
        ..reset()
        ..moveTo(-6.5, 12.5)
        ..lineTo(-10.5, 8)
        ..lineTo(-4.5, 6.5);
      c.drawPath(_path, _stroke);
    } else {
      _stroke.shader = _discard;
      c.drawCircle(Offset.zero, 11, _stroke);
      _line(c, -8, -8, 8, 8);
    }
    _stroke.shader = null;
    c.restore();
  }

  void _drawPage(Canvas canvas, FrostCardFrame f, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_bg));
    canvas.save();
    canvas.scale(size.width / _refW);
    canvas.drawPicture(_page ??= _bakePage());
    for (var i = 0; i < 3; i++) {
      final x = _tileXs[i];
      final k = 1 - .04 * f.press[i];
      canvas.save();
      canvas.translate(x + _tileW / 2, _tileY + _tileH / 2);
      canvas.scale(k);
      canvas.translate(-(x + _tileW / 2), -(_tileY + _tileH / 2));
      final tint = i == 0 ? f.frozenLabel : 0.0;
      _fill.color = Color.from(
        alpha: 1,
        red: _M.mix(1, .9, tint),
        green: _M.mix(1, .95, tint),
        blue: 1,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, _tileY, _tileW, _tileH),
          const Radius.circular(_tileRadius),
        ),
        _fill,
      );
      _icon(canvas, i, x + _tileW / 2, _iconY, i == 0 ? f.spin : 0);
      final cx = x + _tileW / 2;
      if (i == 0) {
        final p = f.frozenLabel;
        _label(
          canvas,
          'Freeze',
          cx - _inkWidth['Freeze']! / 2,
          _labelY + 5.4 - 6 * p,
          _ink,
          1 - p,
        );
        _label(
          canvas,
          'Unfreeze',
          cx - _inkWidth['Unfreeze']! / 2,
          _labelY + 5.4 + 6 * (1 - p),
          _ink,
          p,
        );
      } else {
        final copy = _tiles[i];
        _label(canvas, copy, cx - _inkWidth[copy]! / 2, _labelY + 5.4, _ink, 1);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _setIce(
    ui.FragmentShader shader,
    FrostCardFrame f,
    double amb,
    double mask,
  ) {
    shader
      ..setFloat(0, _card.width)
      ..setFloat(1, _card.height)
      ..setFloat(2, f.cx)
      ..setFloat(3, f.cy)
      ..setFloat(4, f.frost)
      ..setFloat(5, f.melt)
      ..setFloat(6, amb)
      ..setFloat(7, mask);
  }

  void _projection(FrostCardFrame f, FrostCardDriver d, double scale) {
    final centerX = _card.center.dx * scale, centerY = _card.center.dy * scale;
    final positionX = centerX + f.out * 460 * scale;
    final positionY = centerY + (1 - f.drop) * -330 * scale;
    final rotation = (f.out * 24 + (1 - f.drop) * -8) * math.pi / 180;
    final sc = .94 + .06 * f.drop;
    final active = d.tiltX.abs() > .001 || d.tiltY.abs() > .001;
    final ax = active ? -d.tiltY * .22 : 0.0;
    final ay = active ? d.tiltX * .28 : 0.0;
    final a = math.cos(ay), b = math.sin(ay) * math.sin(ax), e = math.cos(ax);
    final qx = math.sin(ay) / (700 * scale);
    final qy = -math.cos(ay) * math.sin(ax) / (700 * scale);
    final cr = math.cos(rotation), sr = math.sin(rotation);
    final xx = sc * cr * a + positionX * qx;
    final xy = sc * (cr * b - sr * e) + positionX * qy;
    final yx = sc * sr * a + positionY * qx;
    final yy = sc * (sr * b + cr * e) + positionY * qy;
    // CATransform3D's fields in memory order are Flutter's column-major storage.
    _matrix.fillRange(0, 16, 0);
    _matrix[0] = xx;
    _matrix[4] = xy;
    _matrix[12] = positionX - xx * centerX - xy * centerY;
    _matrix[1] = yx;
    _matrix[5] = yy;
    _matrix[13] = positionY - yx * centerX - yy * centerY;
    _matrix[3] = qx;
    _matrix[7] = qy;
    _matrix[15] = 1 - qx * centerX - qy * centerY;
    _matrix[10] = 1;
  }

  void _drawCard(
    Canvas canvas,
    FrostCardFrame f,
    FrostCardDriver d,
    Size size,
  ) {
    if (f.card <= .5) return;
    final card = _cardImage ??= _bakeCard();
    final frosted = _frosted ??= _bakeFrosted(card);
    final s = size.width / _refW;
    _projection(f, d, s);
    canvas.save();
    canvas.transform(_matrix);
    canvas.scale(s);
    canvas.translate(_card.left, _card.top);
    final w = _card.width, h = _card.height;
    final bounds = Rect.fromLTWH(0, 0, w, h);
    final src = Rect.fromLTWH(
      0,
      0,
      card.width.toDouble(),
      card.height.toDouble(),
    );
    if (f.shred >= 0) {
      const n = 14;
      final sw = w / n;
      for (var i = 0; i < n; i++) {
        final order = (i * 7) % n;
        final u = math.max(0.0, (f.shred - .18 - order * .025) / .6);
        final gap = _M.smooth(f.shred / .18) * (i - (n - 1) / 2) * .9;
        final fall = 520 * u * u;
        final rotation = (i.isEven ? 1.0 : -1.0) * 18 * u;
        final alpha = 1 - _M.smooth((u - .6) / .4);
        if (alpha <= .01) continue;
        canvas.save();
        canvas.translate(i * sw + sw / 2 + gap, h / 2 + fall);
        canvas.rotate(rotation * math.pi / 180);
        final k = card.width / w;
        canvas.drawImageRect(
          card,
          Rect.fromLTWH(i * sw * k, 0, sw * k, card.height.toDouble()),
          Rect.fromLTWH(-sw / 2, -h / 2, sw, h),
          _image..color = rgb(0xFFFFFF, alpha),
        );
        canvas.restore();
      }
      _image.color = rgb(0xFFFFFF);
      canvas.restore();
      return;
    }
    final rr = RRect.fromRectAndRadius(
      bounds,
      const Radius.circular(_cardRadius),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(6, 12, w - 12, h),
        const Radius.circular(14),
      ),
      _shadow,
    );
    canvas.drawImageRect(card, src, bounds, _image);
    canvas.save();
    canvas.clipRRect(rr);
    final sx =
        w * (.5 + .45 * d.tiltX) + (f.shine >= 0 ? _M.mix(-w, w, f.shine) : 0);
    canvas.drawRect(
      bounds,
      _layer
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(
          Offset(sx - 60, 0),
          Offset(sx + 60, h),
          [
            rgb(0xFFFFFF, 0),
            rgb(0xFFFFFF, f.shine >= 0 ? .5 : .18),
            rgb(0xFFFFFF, 0),
          ],
          [0, .5, 1],
        ),
    );
    _layer
      ..blendMode = BlendMode.srcOver
      ..shader = null;
    final program = FrostCardControlsResources.program;
    if (f.frost > .001 && program != null) {
      final mask = _mask ??= program.fragmentShader();
      final ice = _ice ??= program.fragmentShader();
      _setIce(mask, f, d.amb, 1);
      _setIce(ice, f, d.amb, 0);
      canvas.saveLayer(bounds, _layer);
      canvas.drawImageRect(frosted, src, bounds, _image);
      canvas.drawRect(
        bounds,
        _fill
          ..color = rgb(0xFFFFFF)
          ..shader = mask
          ..blendMode = BlendMode.dstIn,
      );
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver;
      canvas.restore();
      canvas.drawRect(
        bounds,
        _fill
          ..color = Color.from(
            alpha: .12 * math.min(1, f.frost) * (1 - f.melt),
            red: .55,
            green: .75,
            blue: 1,
          ),
      );
      canvas.drawRect(
        bounds,
        _fill
          ..color = rgb(0xFFFFFF)
          ..shader = ice,
      );
      _fill.shader = null;
      final iced = _M.smooth((f.frost - .85) / .3) * (1 - f.melt);
      if (iced > .01) {
        _stroke
          ..blendMode = BlendMode.plus
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.butt;
        _fill.blendMode = BlendMode.plus;
        for (var k = 0; k < 9; k++) {
          final hx = math.sin((k + 1) * 78.233) * 43758.5453;
          final hy = math.sin((k + 1) * 12.9898) * 43758.5453;
          final px = (hx - hx.floorToDouble()) * (w - 30) + 15;
          final py = (hy - hy.floorToDouble()) * (h - 30) + 15;
          final tw = math.max(
            0.0,
            math.sin(2 * math.pi * (d.amb / 3 + k * .37) + d.tiltX * 3),
          );
          final a = iced * tw * tw * tw;
          if (a < .02) continue;
          final arm = 3 + 5 * tw;
          _stroke.color = rgb(0xFFFFFF, .85 * a);
          _line(canvas, px - arm, py, px + arm, py);
          _line(canvas, px, py - arm, px, py + arm);
          canvas.drawCircle(
            Offset(px, py),
            1.6,
            _fill..color = rgb(0xFFFFFF, .85 * a),
          );
        }
        _stroke
          ..blendMode = BlendMode.srcOver
          ..strokeCap = StrokeCap.round;
        _fill.blendMode = BlendMode.srcOver;
      }
    }
    if (f.drips >= 0) {
      for (var k = 0; k < 7; k++) {
        final x = 24 + (k * 53.0) % (w - 40);
        final st = .12 * ((k * 3) % 5);
        final u = math.max(0.0, (f.drips - st) / (1 - st));
        if (u <= 0) continue;
        final length = 26 + 34 * u;
        final yb = 20 + (h + 10) * u * u;
        final alpha = .5 * (1 - _M.smooth((u - .75) / .25));
        _stroke
          ..strokeWidth = 3
          ..shader = ui.Gradient.linear(Offset(x, yb - length), Offset(x, yb), [
            rgb(0xCFE6FF, 0),
            rgb(0xBFDDFF, alpha),
          ]);
        _line(canvas, x, yb - length, x, yb);
        _stroke.shader = null;
        canvas.drawCircle(
          Offset(x, yb + 1),
          2.6,
          _fill..color = rgb(0xE8F4FF, alpha * 1.4),
        );
      }
    }
    canvas.restore();
    final cold = _M.smooth((f.frost - .85) / .3) * (1 - f.melt);
    if (cold > .01) {
      for (var k = 0; k < 5; k++) {
        final u = (d.amb / 4.5 + k / 5) % 1;
        final x =
            w * (.12 + .19 * k) + 10 * math.sin(2 * math.pi * (u + k * .3));
        final y = h - 6 + 46 * u;
        final a = cold * .32 * math.sin(math.pi * u);
        _mist.color = Color.from(alpha: a, red: .86, green: .93, blue: 1);
        canvas.drawOval(
          Rect.fromLTWH(x - 26 - 14 * u, y - 7, 52 + 28 * u, 14 + 6 * u),
          _mist,
        );
      }
    }
    final k = f.frozenLabel * (1 - f.melt);
    if (k > .01) {
      canvas.save();
      canvas.translate(w - 58, 16);
      canvas.scale(.9 + .1 * k);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -3, 52, 22),
          const Radius.circular(11),
        ),
        _fill..color = rgb(0xFFFFFF, .75 * k),
      );
      _label(canvas, 'Frozen', 5, 12.5, 0x2E5DD8, k);
      canvas.restore();
    }
    canvas.restore();
  }

  void _scene(Canvas canvas, FrostCardFrame f, FrostCardDriver d, Size size) {
    _drawPage(canvas, f, size);
    _drawCard(canvas, f, d, size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final previewing = s.widget.previewTime != null;
    if (s.reducedMotion && !previewing) {
      _scene(canvas, s.restFrame, s._restDriver, size);
      if (s.iced > .001) {
        paintGroup(
          canvas,
          Offset.zero & size,
          s.iced,
          () => _scene(canvas, s.icedFrame, s._restDriver, size),
        );
      }
      return;
    }
    _scene(canvas, s.frame, s.driver, size);
  }

  @override
  bool shouldRepaint(_FrostCardControlsPainter old) => false;
}
