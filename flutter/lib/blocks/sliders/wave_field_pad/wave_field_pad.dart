import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';

typedef _K = WaveFieldPadMetrics;

/// The block's shaders, loaded once.
abstract final class WaveFieldPadResources {
  static ui.FragmentProgram? page, surface;
  static Future<void>? _loading;

  static bool get ready => page != null && surface != null;

  static Future<void> load() => _loading ??= () async {
    page = await ui.FragmentProgram.fromAsset(
      'lib/blocks/sliders/wave_field_pad/page.frag',
    );
    surface = await ui.FragmentProgram.fromAsset(
      'lib/blocks/sliders/wave_field_pad/surface.frag',
    );
  }();
}

/// A sleep-sound mix pad. A warm puck presses a gridded membrane; while it comes to rest, the sand
/// density is sampled from the Chladni field of the current mix, so the bright grains collect on that
/// figure. Above it a teal wave and a rolling read-out give the beat (Hz) of the mix.
///
/// [autoPlay] is a 9 s loop (a pure function of time): the puck is pressed and carried to a corner,
/// the sand forms, it is carried to the opposite corner, flung into the right wall and springs home.
/// A touch takes the pad over (drag, fling, double tap to recenter); 2 s after the last touch it
/// springs home and the loop resumes. Reduce Motion: the puck follows the finger without springs or
/// ripples, the sand forms at once and the wave holds still.
class WaveFieldPad extends StatefulWidget {
  const WaveFieldPad({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onClose,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;
  final VoidCallback? onClose;

  static const double loop = _K.loop;

  @override
  State<WaveFieldPad> createState() => _WaveFieldPadState();
}

enum _Grip { none, pad, tab, close }

class _WaveFieldPadState extends State<WaveFieldPad>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = WaveFieldPadFrame();
  final _previous = WaveFieldPadFrame();
  WaveFieldPadLive live = WaveFieldPadLive();

  /// Whether the loop plays (else [live] draws).
  bool automatic = true;
  double loopClock = 0, _beatOffset = 0;
  int selectedTab = 0;
  int _pressedTab = -1;
  final _repaint = ValueNotifier(0);
  late final _painter = _Painter(this, _repaint);

  int? _pointer;
  _Grip _grip = _Grip.none;
  Offset _start = Offset.zero;
  Duration _downAt = Duration.zero;
  Duration? _lastTap;
  VelocityTracker? _tracker;

  /// Scene placement, from the last layout.
  double scale = 1, top = 0;

  bool get _preview => widget.previewTime != null;
  bool get _loops => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    WaveFieldPadResources.load().then((_) {
      if (mounted) _repaint.value++;
    });
    _restart();
  }

  void _restart() {
    loopClock = 0;
    _beatOffset = 0;
    live = WaveFieldPadLive()..setReduced(reducedMotion);
    automatic = _loops || _preview;
    _present();
  }

  @override
  bool get moving => !_preview && !(!automatic && live.resting);

  @override
  void onReducedMotion(bool reduced) {
    if (_preview) return;
    _capture();
    live.setReduced(reduced);
    _present();
  }

  @override
  void didUpdateWidget(WaveFieldPad old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay) {
      _restart();
    }
    wake();
  }

  /// The loop hands its current frame to the finger (Swift's `captureAutoplay`).
  void _capture() {
    if (!automatic || _preview) return;
    frame.setLoop(loopClock, beatOffset: _beatOffset);
    _previous.setLoop(loopClock - 1 / 60, beatOffset: _beatOffset);
    live = WaveFieldPadLive.from(frame, _previous);
    automatic = false;
  }

  @override
  void onTick(double now, double dt) {
    if (_preview) return;
    if (automatic) {
      loopClock = (loopClock + dt) % _K.loop;
    } else {
      live.step(dt, autoplayAllowed: _loops);
      if (live.returning &&
          live.motion == WaveFieldPadMotion.idle &&
          live.time - live.lastTouch >= 2.65 &&
          _loops) {
        _beatOffset = live.beat;
        loopClock = 0;
        automatic = true;
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      frame.setLoop(preview);
    } else if (automatic) {
      frame.setLoop(loopClock, beatOffset: _beatOffset);
    } else {
      final l = live;
      for (var i = 0; i < l.wallEvents; i++) {
        HapticFeedback.heavyImpact();
      }
      for (var i = 0; i < l.selectionEvents; i++) {
        HapticFeedback.selectionClick();
      }
      for (var i = 0; i < l.softEvents + l.lightEvents; i++) {
        HapticFeedback.lightImpact();
      }
      l
        ..wallEvents = 0
        ..selectionEvents = 0
        ..softEvents = 0
        ..lightEvents = 0;
      l.frameInto(frame);
    }
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  // MARK: touch

  Rect get _padRect => Rect.fromLTWH(
    _K.padX * scale,
    top + _K.padY * scale,
    _K.side * scale,
    _K.side * scale,
  );

  int _tabAt(Offset p) {
    final y = (p.dy - top) / scale, x = p.dx / scale;
    if ((y - 758).abs() > 22) return -1;
    for (var i = 0; i < 3; i++) {
      final r = _Painter.tabRect(i);
      if (x >= r.left && x <= r.right) return i;
    }
    return -1;
  }

  bool _onClose(Offset p) {
    final x = p.dx / scale, y = (p.dy - top) / scale;
    return (x - 360).abs() <= 22 && (y - 98).abs() <= 22;
  }

  (double, double) _raw(Offset p) {
    final pad = _padRect;
    return _K.rawUV((p.dx - pad.left) / scale, (p.dy - pad.top) / scale);
  }

  void _down(PointerDownEvent e) {
    if (_preview || _pointer != null) return;
    final p = e.localPosition;
    if (_padRect.contains(p)) {
      _grip = _Grip.pad;
      _capture();
      final (u, v) = _raw(p);
      if (live.motion != WaveFieldPadMotion.drag) live.down(u, v);
    } else if (_tabAt(p) >= 0) {
      _grip = _Grip.tab;
      _pressedTab = _tabAt(p);
    } else if (_onClose(p)) {
      _grip = _Grip.close;
    } else {
      return;
    }
    _pointer = e.pointer;
    _start = p;
    _downAt = e.timeStamp;
    _tracker = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, p);
    _present();
    wake();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _tracker?.addPosition(e.timeStamp, e.localPosition);
    if (_grip == _Grip.pad) {
      final (u, v) = _raw(e.localPosition);
      live.move(u, v);
      wake();
    }
  }

  void _up(PointerEvent e, {bool cancelled = false}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final p = e.localPosition;
    switch (_grip) {
      case _Grip.pad:
        final v = cancelled
            ? Offset.zero
            : _tracker?.getVelocity().pixelsPerSecond ?? Offset.zero;
        live.release(v.dx / (scale * 266), -v.dy / (scale * 266));
        // A double tap (two short taps within 0.3 s) recenters the mix.
        final tap =
            !cancelled &&
            (p - _start).distance < 10 &&
            e.timeStamp - _downAt < const Duration(milliseconds: 300);
        if (tap) {
          final last = _lastTap;
          if (last != null &&
              e.timeStamp - last < const Duration(milliseconds: 350)) {
            _lastTap = null;
            _recenter();
          } else {
            _lastTap = e.timeStamp;
          }
        }
      case _Grip.tab:
        final i = _tabAt(p);
        if (!cancelled && i == _pressedTab) _selectTab(i);
        _pressedTab = -1;
      case _Grip.close:
        if (!cancelled && _onClose(p)) _close();
      case _Grip.none:
        break;
    }
    _grip = _Grip.none;
    _tracker = null;
    _present();
    wake();
  }

  void _selectTab(int i) {
    setState(() => selectedTab = i);
    live.selectionEvents++;
    if (automatic) HapticFeedback.selectionClick();
  }

  void _close() {
    HapticFeedback.lightImpact();
    widget.onClose?.call();
  }

  void _recenter() {
    _capture();
    HapticFeedback.mediumImpact();
    live.home();
    _present();
    wake();
  }

  void _adjust(double mix, double intensity) {
    _capture();
    live.adjust(mix, intensity);
    _present();
    wake();
  }

  static const _increaseIntensity = CustomSemanticsAction(
    label: 'Increase intensity',
  );
  static const _decreaseIntensity = CustomSemanticsAction(
    label: 'Decrease intensity',
  );
  static const _recenterMix = CustomSemanticsAction(label: 'Recenter mix');

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth, h = box.maxHeight;
        final bottom = h - insets.bottom - 12;
        scale = math.max(
          .01,
          math.min(
            w / _K.width,
            math.min(bottom / 780, (bottom - insets.top) / 704),
          ),
        );
        top = math.max(0, insets.top - 76 * scale);
        final f = frame;
        final mix = (f.u.clamp(0.0, 1.0) * 100).round();
        final intensity = (f.v.clamp(0.0, 1.0) * 100).round();
        final sceneLeft = (w - _K.width * scale) / 2;
        Rect design(double x, double y, double rw, double rh) => Rect.fromLTWH(
          sceneLeft + x * scale,
          top + y * scale,
          rw * scale,
          rh * scale,
        );
        return Stack(
          children: [
            Positioned.fill(
              child: Listener(
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: (e) => _up(e, cancelled: true),
                child: CustomPaint(painter: _painter),
              ),
            ),
            Positioned.fromRect(
              rect: design(338, 76, 44, 44),
              child: Semantics(button: true, label: 'Close', onTap: _close),
            ),
            Positioned.fromRect(
              rect: design(_K.padX, _K.padY, _K.side, _K.side),
              child: Semantics(
                label: 'Mix and intensity pad',
                value:
                    '$mix% waves, $intensity% intensity, ${f.hz.round()} Hertz',
                increasedValue:
                    '${math.min(100, mix + 10)}% waves, $intensity% intensity',
                decreasedValue:
                    '${math.max(0, mix - 10)}% waves, $intensity% intensity',
                hint:
                    'Adjust the mix, or choose an action to adjust intensity or recenter.',
                onIncrease: () => _adjust(.1, 0),
                onDecrease: () => _adjust(-.1, 0),
                customSemanticsActions: {
                  _increaseIntensity: () => _adjust(0, .1),
                  _decreaseIntensity: () => _adjust(0, -.1),
                  _recenterMix: _recenter,
                },
              ),
            ),
            for (var i = 0; i < 3; i++)
              Positioned.fromRect(
                rect: () {
                  final r = _Painter.tabRect(i);
                  return design(r.left, r.top, r.width, r.height);
                }(),
                child: Semantics(
                  button: true,
                  selected: selectedTab == i,
                  label: _Painter.tabs[i],
                  onTap: () => _selectTab(i),
                ),
              ),
          ],
        );
      },
    );
  }
}

// MARK: glyphs

/// The 24-unit vector glyphs (Swift's `WaveFieldPadGlyph`): 0 tune, 1 sounds, 2 timers, 3 close.
Path _glyph(int index, double size) {
  final p = Path();
  void arc(
    double x,
    double y,
    double r,
    double start,
    double end, {
    bool clockwise = false,
  }) {
    var sweep = end - start;
    if (!clockwise && sweep < 0) sweep += 360;
    if (clockwise && sweep > 0) sweep -= 360;
    p.arcTo(
      Rect.fromCircle(center: Offset(x, y), radius: r),
      start * math.pi / 180,
      sweep * math.pi / 180,
      false,
    );
  }

  switch (index) {
    case 3:
      p
        ..moveTo(7, 7)
        ..lineTo(17, 17)
        ..moveTo(17, 7)
        ..lineTo(7, 17);
    case 0:
      p
        ..moveTo(3.5, 8.5)
        ..lineTo(3.5, 6.5);
      arc(6.5, 6.5, 3, 180, 270);
      p
        ..lineTo(8.5, 3.5)
        ..moveTo(15.5, 3.5)
        ..lineTo(17.5, 3.5);
      arc(17.5, 6.5, 3, 270, 360);
      p
        ..lineTo(20.5, 8.5)
        ..moveTo(20.5, 15.5)
        ..lineTo(20.5, 17.5);
      arc(17.5, 17.5, 3, 0, 90);
      p
        ..lineTo(15.5, 20.5)
        ..moveTo(8.5, 20.5)
        ..lineTo(6.5, 20.5);
      arc(6.5, 17.5, 3, 90, 180);
      p
        ..lineTo(3.5, 15.5)
        ..addOval(const Rect.fromLTWH(9.25, 9.25, 5.5, 5.5));
    case 1:
      p
        ..moveTo(4, 9.75)
        ..lineTo(7.25, 9.75)
        ..lineTo(12, 5.5)
        ..lineTo(12, 18.5)
        ..lineTo(7.25, 14.25)
        ..lineTo(4, 14.25)
        ..close()
        ..moveTo(15.5, 9.2);
      arc(12.504, 12, 4.1, -43.08, 43.08);
      p.moveTo(18.4, 6.6);
      arc(12.497, 12, 8, -42.45, 42.45);
    default:
      p.moveTo(14.6, 3.6);
      arc(11.984, 12.002, 8.8, -72.71, -3.92, clockwise: true);
      p
        ..moveTo(12, 7.8)
        ..lineTo(12, 12.3)
        ..lineTo(15, 14.2)
        ..moveTo(19.3, 2.6)
        ..quadraticBezierTo(19.6, 4.5, 21.5, 4.8)
        ..quadraticBezierTo(19.6, 5.1, 19.3, 7)
        ..quadraticBezierTo(19, 5.1, 17.1, 4.8)
        ..quadraticBezierTo(19, 4.5, 19.3, 2.6)
        ..close();
  }
  final k = size / 24;
  return p.transform(
    Float64List.fromList([k, 0, 0, 0, 0, k, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]),
  );
}

// MARK: painting

Color _hex(int v, [double a = 1]) =>
    Color((v & 0xFFFFFF) | ((a.clamp(0.0, 1.0) * 255).round() << 24));

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);

  final _WaveFieldPadState state;

  static const tabs = ['Tune mix', 'Sounds', 'Timers'];

  static Rect tabRect(int i) {
    const widths = [134.0, 112.0, 112.0];
    var x = 201 - (134 + 112 + 112 + 20) / 2;
    for (var j = 0; j < i; j++) {
      x += widths[j] + 10;
    }
    return Rect.fromLTWH(x, 736, widths[i], 44);
  }

  static const _regular = 'WaveFieldPadOutfitRegular';
  static const _medium = 'WaveFieldPadOutfitMedium';
  static const _tabular = 'WaveFieldPadOutfitTabularMedium';
  static const _ink = Color(0xFFF2F4F1);
  static const _ink2 = Color(0xFFE3E7E2);
  static const _mute = Color(0xFF7D857D);
  static const _teal = 0x3FD6A8;

  static TextStyle _style(
    String family,
    double size,
    Color color, {
    List<Shadow>? shadows,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: color,
    shadows: shadows,
  );

  static final _digit = _style(_tabular, 30, _ink);
  static final _hz = _style(_medium, 30, _ink);
  static final _band = _style(_regular, 15, _ink2);
  static final _title = _style(_medium, 22, _ink);
  static final _sub = _style(_regular, 13, _mute);
  static final _label = _style(
    _medium,
    13,
    _ink,
    shadows: [Shadow(color: _hex(0, .8), blurRadius: 3)],
  );
  static final _tabOn = _style(_medium, 14, const Color(0xFF17161A));
  static final _tabOff = _style(_medium, 14, const Color(0xFFE6E6E4));

  final _painters = <(String, TextStyle), TextPainter>{};

  TextPainter _text(String s, TextStyle style) =>
      _painters[(s, style)] ??= TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();

  void _fontsChanged() {
    for (final p in _painters.values) {
      p.dispose();
    }
    _painters.clear();
  }

  bool _watching = false;

  static final _glyphs = [for (var i = 0; i < 3; i++) _glyph(i, 18)];
  static final _closeGlyph = _glyph(3, 24);

  // Puck gradients, at the origin with unit radius; placed by the canvas.
  static final _haloShader = ui.Gradient.radial(
    Offset.zero,
    100,
    [
      _hex(0xF0801E, .55),
      _hex(0xF0801E, .55),
      _hex(0xF0801E, .18),
      _hex(0xF0801E, 0),
    ],
    [0, .44, .72, 1],
  );
  static final _bodyShader = ui.Gradient.radial(
    Offset.zero,
    1,
    [
      const Color(0xFFF4D28C),
      const Color(0xFFF4D28C),
      const Color(0xFFF79A2E),
      const Color(0xFFEE7A1A),
      const Color(0xFFC85A14),
    ],
    [0, .16, .5, .84, 1],
  );
  static final _rimShader = ui.Gradient.linear(
    const Offset(-1, -1),
    const Offset(.4, .4),
    [_hex(0xFFE2B0, .6), _hex(0xFFE2B0, 0)],
  );
  static final _specShader = ui.Gradient.linear(
    const Offset(0, -4),
    const Offset(0, 4),
    [_hex(0xFFFFFF, .55), _hex(0xFFFFFF, .08)],
  );

  ui.FragmentShader? _page, _surface;
  final _fill = Paint();
  final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _wavePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round;
  final _glow = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  final _shadow = Paint()
    ..color = _hex(0, .35)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  final _spec = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .8);
  final _layer = Paint();
  final _wave = Path();
  final _plus = Path();
  final _clip = Path();

  @override
  void paint(Canvas canvas, Size size) {
    if (!_watching) {
      _watching = true;
      PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    }
    final s = state.scale, top = state.top, f = state.frame;
    canvas.drawRect(Offset.zero & size, _fill..color = const Color(0xFF151216));
    final sceneH = (size.height - top) / s;
    canvas
      ..save()
      ..translate((size.width - _K.width * s) / 2, top)
      ..scale(s)
      ..clipRect(Rect.fromLTWH(0, 0, _K.width, sceneH));

    _drawPage(canvas, f, sceneH);
    _stroke
      ..color = const Color(0xFFE9ECE8)
      ..strokeWidth = 2;
    canvas
      ..save()
      ..translate(348, 86)
      ..drawPath(_closeGlyph, _stroke)
      ..restore();
    _drawWave(canvas, f);
    _drawReadout(canvas, f);
    _drawSurface(canvas, f, s);
    _drawLabels(canvas, f);
    _drawPuck(canvas, f);
    _drawTabs(canvas);
    canvas.restore();
  }

  void _drawPage(Canvas canvas, WaveFieldPadFrame f, double sceneH) {
    final program = WaveFieldPadResources.page;
    if (program == null) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, _K.width, sceneH),
        _fill..color = const Color(0xFF1A1F1B),
      );
      return;
    }
    final sh = _page ??= program.fragmentShader();
    final k0 = ((f.dentU - .42) / .38).clamp(0.0, 1.0);
    final k = k0 * k0 * (3 - 2 * k0);
    sh
      ..setFloat(0, 201)
      ..setFloat(1, 180)
      ..setFloat(2, -20 + 442 * k)
      ..setFloat(3, 356 + 44 + (1 - f.dentV) * 266)
      ..setFloat(4, 1)
      ..setFloat(5, 356)
      ..setFloat(6, 710)
      ..setFloat(7, 0);
    _fill
      ..shader = sh
      ..color = const Color(0xFFFFFFFF);
    canvas.drawRect(Rect.fromLTWH(0, 0, _K.width, sceneH), _fill);
    _fill.shader = null;
  }

  static const _strands = [-2, 2, -1, 1, 0];
  static const _strandAlpha = [.14, .22, .32, .48, 1.0];

  void _drawWave(Canvas canvas, WaveFieldPadFrame f) {
    const span = 342.0, left = 30.0, centerY = 180.0;
    final v = f.dentV.clamp(0.0, 1.0);
    final amplitude = v >= .5 ? 14 + 78.6 * (v - .5) : 14 + 23 * (v - .5);
    final mix = f.dentU.clamp(0.0, 1.0);
    final baseSpread = mix >= .5
        ? 6 + 26.7 * (mix - .5)
        : 6 + 14.3 * (mix - .5);
    final spread = (baseSpread + (3 - baseSpread) * f.settle) * (1 - f.lock);
    final pulse = math.cos(2 * math.pi * f.beat);
    final cycles = 2.6 + .35 * f.hz;
    final loops = math.max(1, (1 + 3 * f.u).round());
    for (var si = 0; si < 5; si++) {
      final strand = _strands[si];
      _wave.reset();
      var open = false;
      for (var i = 0; i <= 96; i++) {
        final q = i / 96, gap = (q - .5).abs();
        if (gap < .105) {
          open = false;
          continue;
        }
        final t0 = ((gap - .105) / .1).clamp(0.0, 1.0);
        final taper = t0 * t0 * (3 - 2 * t0);
        final envelope = math.pow(math.sin(math.pi * q), 1.3) * taper;
        final phase = strand * spread / 90 - .5 * f.beat;
        final travelling =
            envelope *
            (.78 + .22 * pulse) *
            math.sin(2 * math.pi * (cycles * q + phase));
        final standing = taper * pulse * math.sin(math.pi * loops * q);
        final y =
            centerY +
            amplitude *
                ((1 - f.lock) * travelling + f.lock * standing) *
                (1 - .1 * strand.abs());
        final x = left + q * span;
        if (open) {
          _wave.lineTo(x, y);
        } else {
          _wave.moveTo(x, y);
          open = true;
        }
      }
      _wavePaint
        ..color = _hex(_teal, _strandAlpha[si])
        ..strokeWidth = strand == 0 ? 2.5 : 1.5;
      canvas.drawPath(_wave, _wavePaint);
    }
    final o = f.flash * f.lock;
    if (o <= 0) return;
    final n = math.max(1, (1 + 3 * f.u.clamp(0.0, 1.0)).round());
    for (var j = 1; j <= 3; j++) {
      if (j >= n) break;
      final q = j / n;
      if ((q - .5).abs() <= .135) continue;
      final c = Offset(left + q * span, centerY);
      canvas
        ..drawCircle(c, 9, _glow..color = _hex(0xFFC978, .45 * o))
        ..drawCircle(c, 3.5, _fill..color = _hex(0xFFE7BD, o));
    }
  }

  void _drawReadout(Canvas canvas, WaveFieldPadFrame f) {
    final h = f.hz.clamp(1.0, 4.0), base = h.floorToDouble();
    final roll = ((h - base - .3) / .4).clamp(0.0, 1.0);
    final frequency = math.min(base + roll * roll * (3 - 2 * roll), 4.0);
    final hz = _text('Hz', _hz);
    final width = 19 + hz.width;
    final x0 = 201 - width / 2;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(x0, 170 - 18, 19, 36));
    for (var d = 1; d <= 4; d++) {
      final cy = 170 + (d - 1 - (frequency - 1)) * 36;
      if ((cy - 170).abs() >= 36) continue;
      final p = _text('$d', _digit);
      p.paint(canvas, Offset(x0 + 9.5 - p.width / 2, cy - p.height / 2));
    }
    canvas.restore();
    hz.paint(canvas, Offset(x0 + 19, 170 - hz.height / 2));

    final band = ((f.hz - 1.42) / .16).clamp(0.0, 1.0);
    final shift = band * band * (3 - 2 * band) * 20;
    final deep = _text('Deep Delta', _band), delta = _text('Delta', _band);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 194, _K.width, 20));
    deep.paint(
      canvas,
      Offset(201 - deep.width / 2, 204 - shift - deep.height / 2),
    );
    delta.paint(
      canvas,
      Offset(201 - delta.width / 2, 224 - shift - delta.height / 2),
    );
    canvas.restore();

    final title = _text("Shape tonight's mix", _title);
    title.paint(canvas, Offset(201 - title.width / 2, 268 - title.height / 2));
    final sub = _text('Slide the ember to balance sounds and waves.', _sub);
    sub.paint(canvas, Offset(201 - sub.width / 2, 298 - sub.height / 2));
  }

  void _drawSurface(Canvas canvas, WaveFieldPadFrame f, double s) {
    final program = WaveFieldPadResources.surface;
    if (program == null) return;
    final sh = _surface ??= program.fragmentShader();
    final dpr =
        ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 3;
    final u = f.u.clamp(0.0, 1.0), v = f.v.clamp(0.0, 1.0);
    final light = .85 + .15 * ((f.halo - .38) / .17).clamp(0.0, 1.0);
    final values = <double>[
      // pad
      _K.padX, _K.padY, _K.side, _K.side,
      // rad, px, puckR, depth
      28, 1 / (s * dpr), 44 * f.puckScale, 16 + 6 * f.press,
      // puck, dent
      f.localX, f.localY, 44 + f.dentU * 266, 44 + (1 - f.dentV) * 266,
    ];
    for (var i = 0; i < values.length; i++) {
      sh.setFloat(i, values[i]);
    }
    var i = values.length;
    for (final r in [f.rip0, f.rip1]) {
      for (var j = 0; j < 4; j++) {
        sh.setFloat(i++, r[j]);
      }
    }
    sh
      ..setFloat(i++, f.settle)
      ..setFloat(i++, f.ring)
      ..setFloat(i++, 1 + 3 * u)
      ..setFloat(i++, 2 + 3 * u + 2 * v)
      ..setFloat(i++, f.wallX)
      ..setFloat(i++, f.wallY)
      ..setFloat(i++, f.reduced ? 0 : -.3 * (f.u - .5) * 266)
      ..setFloat(i++, f.reduced ? 0 : .3 * (f.v - .5) * 266)
      ..setFloat(i++, f.velX)
      ..setFloat(i++, f.velY)
      ..setFloat(i++, f.reduced ? 0 : ((f.time * 30).floor() % 270).toDouble())
      ..setFloat(i++, 14)
      ..setFloat(i++, 56)
      ..setFloat(i++, light)
      ..setFloat(i++, f.reduced ? 0 : 26)
      ..setFloat(i++, 0);
    _fill
      ..shader = sh
      ..color = const Color(0xFFFFFFFF);
    canvas.drawRect(
      const Rect.fromLTWH(_K.padX, _K.padY, _K.side, _K.side).inflate(60),
      _fill,
    );
    _fill.shader = null;
  }

  static const _labels = ['Intense', 'Easy', 'Sounds', 'Waves'];
  static const _labelAt = [
    Offset(201, _K.padY + 22),
    Offset(201, _K.padY + _K.side - 22),
    Offset(_K.padX + 22, _K.padY + _K.side / 2),
    Offset(_K.padX + _K.side - 22, _K.padY + _K.side / 2),
  ];
  static const _labelTurn = [0.0, 0.0, -math.pi / 2, math.pi / 2];

  void _drawLabels(Canvas canvas, WaveFieldPadFrame f) {
    final px = _K.padX + f.localX, py = _K.padY + f.localY;
    for (var i = 0; i < 4; i++) {
      final a = _labelAt[i];
      final d = math.sqrt(
        (a.dx - px) * (a.dx - px) + (a.dy - py) * (a.dy - py),
      );
      final k = ((d - 38) / 28).clamp(0.0, 1.0);
      final o = k * k * (3 - 2 * k);
      if (o <= 0) continue;
      final p = _text(_labels[i], _label);
      canvas
        ..save()
        ..translate(a.dx, a.dy)
        ..rotate(_labelTurn[i]);
      final at = Offset(-p.width / 2, -p.height / 2);
      if (o < .999) {
        canvas.saveLayer(
          Rect.fromLTWH(at.dx - 8, at.dy - 8, p.width + 16, p.height + 16),
          _layer..color = _hex(0xFFFFFF, o),
        );
      }
      p.paint(canvas, at);
      if (o < .999) canvas.restore();
      canvas.restore();
    }
  }

  void _drawPuck(Canvas canvas, WaveFieldPadFrame f) {
    final x = _K.padX + f.localX, y = _K.padY + f.localY;
    final r = 44 * f.puckScale;
    // The halo.
    _fill
      ..shader = _haloShader
      ..color = _hex(0xFFFFFF, f.halo / .55);
    canvas
      ..save()
      ..translate(x, y)
      ..drawCircle(Offset.zero, 100, _fill)
      ..restore();
    _fill.shader = null;
    canvas.drawCircle(Offset(x, y + 3), r, _shadow);
    // The dome, lit from a core that leans 4 pt towards where the dent lags.
    final lx = (f.dentU - f.u) * 266, ly = -(f.dentV - f.v) * 266;
    final lag = math.sqrt(lx * lx + ly * ly);
    final k = lag > .001 ? math.min(lag, 4) / lag : 0.0;
    final cx = x - .18 * r + lx * k, cy = y - .2 * r + ly * k;
    final reach = r * 1.2;
    _fill
      ..shader = _bodyShader
      ..color = const Color(0xFFFFFFFF);
    canvas
      ..save()
      ..translate(cx, cy)
      ..scale(reach)
      ..drawCircle(Offset((x - cx) / reach, (y - cy) / reach), r / reach, _fill)
      ..restore();
    _fill.shader = null;
    _stroke
      ..color = _hex(0xFFC07A, .6)
      ..strokeWidth = 1.5;
    canvas.drawCircle(Offset(x, y), r, _stroke);
    _stroke
      ..shader = _rimShader
      ..color = const Color(0xFFFFFFFF)
      ..strokeWidth = 1.5 / r;
    canvas
      ..save()
      ..translate(x, y)
      ..scale(r)
      ..drawCircle(Offset.zero, 1, _stroke)
      ..restore();
    _stroke.shader = null;
    // The specular glint.
    _spec
      ..shader = _specShader
      ..color = const Color(0xFFFFFFFF);
    canvas
      ..save()
      ..translate(x - .4 * r, y - .52 * r)
      ..rotate(-38 * math.pi / 180)
      ..drawOval(const Rect.fromLTWH(-10, -4, 20, 8), _spec)
      ..restore();
    // The plus.
    final arm = 8 * f.puckScale;
    _plus
      ..reset()
      ..moveTo(x - arm, y)
      ..lineTo(x + arm, y)
      ..moveTo(x, y - arm)
      ..lineTo(x, y + arm);
    _stroke
      ..color = const Color(0xFFFFF3DC)
      ..strokeWidth = 2;
    canvas.drawPath(_plus, _stroke);
  }

  void _drawTabs(Canvas canvas) {
    for (var i = 0; i < 3; i++) {
      final r = tabRect(i);
      final on = i == state.selectedTab;
      final press = i == state._pressedTab ? .96 : 1.0;
      final style = on ? _tabOn : _tabOff;
      final label = _text(tabs[i], style);
      canvas
        ..save()
        ..translate(r.center.dx, r.center.dy)
        ..scale(press)
        ..translate(-r.center.dx, -r.center.dy);
      _clip
        ..reset()
        ..addRRect(RRect.fromRectAndRadius(r, const Radius.circular(22)));
      canvas.drawPath(
        _clip,
        _fill..color = on ? const Color(0xFFF6F6F4) : const Color(0xFF1F1C23),
      );
      final w = 18 + 7 + label.width;
      final x0 = r.center.dx - w / 2;
      _stroke
        ..color = style.color!
        ..strokeWidth = 2;
      canvas
        ..save()
        ..translate(x0, r.center.dy - 9)
        ..drawPath(_glyphs[i], _stroke)
        ..restore();
      label.paint(canvas, Offset(x0 + 25, r.center.dy - label.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
