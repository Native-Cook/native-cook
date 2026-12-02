import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlassPiggySavingsMotion;

const _dir = 'lib/blocks/cards/glass_piggy_savings';
const _black = 'GlassPiggySavingsNunitoBlack';
const _bg = 0x03110b;

/// The pig picture and its shader, loaded once.
abstract final class GlassPiggySavingsResources {
  static ui.FragmentProgram? program;
  static ui.Image? pig;
  static Future<void>? _loading;
  static bool get ready => program != null && pig != null;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    program = await ui.FragmentProgram.fromAsset(
      '$_dir/glass_piggy_savings.frag',
    );
    final data = await rootBundle.load('$_dir/assets/pig.png');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    pig = (await codec.getNextFrame()).image;
  }
}

/// A savings goal around an emerald glass piggy bank: a coin tossed from the $20 chip turns over
/// the pig, drops into the slot and sinks, the pig squashes and wobbles while the total counts up
/// and a receipt slides in. Drag a coin from a chip into the pig, or tap the pig to wiggle it.
/// The three sounds of the Swift build are left out (no audio here).
class GlassPiggySavings extends StatefulWidget {
  const GlassPiggySavings({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [GlassPiggySavingsMotion.loop]).
  final double? previewTime;

  @override
  State<GlassPiggySavings> createState() => _GlassPiggySavingsState();
}

class _GlassPiggySavingsState extends State<GlassPiggySavings>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = GlassPiggySavingsFrame();
  final coin = GlassPiggySavingsCoin();
  final _repaint = ValueNotifier(0);
  late final _painter = _GlassPiggySavingsPainter(this, _repaint);
  GlassPiggySavingsLayout? layout;
  double dpr = 1;
  double _last = -10;
  int? _pointer;

  @override
  void initState() {
    super.initState();
    _sync();
    if (!GlassPiggySavingsResources.ready) {
      GlassPiggySavingsResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_bump);
  }

  void _bump() => _repaint.value++;

  void _sync() {
    final p = widget.previewTime;
    if (p != null) {
      frame.reset();
      frame.t = frame.now = math.max(0, p % _M.loop);
    }
  }

  @override
  void didUpdateWidget(GlassPiggySavings old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay) {
      _sync();
      wake();
      _repaint.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    if (widget.previewTime == null) frame.reset();
    _repaint.value++;
  }

  bool get _busy {
    final f = frame;
    return f.held.on ||
        f.now - f.held.dropAt < .3 ||
        f.now - f.held.backAt < .45 ||
        f.now - f.bonusAt < 2.4 ||
        f.pig.energy > .00001;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      !reducedMotion &&
      (widget.autoPlay || _busy || frame.now - _last < 2);

  @override
  void onTick(double now, double raw) {
    final f = frame, dt = math.min(raw, .05);
    f.now += dt;
    final touched = f.held.on || f.now - _last < 2;
    if (widget.autoPlay && !touched) {
      final before = f.t;
      f.t += math.min(raw, .5);
      if (f.t >= _M.loop) f.t -= _M.loop;
      if (before < 2 && f.t >= 2) f.pig.sv -= .7;
      if (before < 2.5 && f.t >= 2.5) {
        f.pig.sv -= 2.2;
        f.plus = 20;
      }
    }
    final hd = f.held;
    if (hd.dropAt > 0 &&
        f.now - hd.dropAt >= .23 &&
        f.now - hd.dropAt - dt < .23) {
      f.pig.sv -= 2.2;
      f.bonus += _M.chips[hd.chip];
      f.bonusAt = f.now;
      f.plus = _M.chips[hd.chip];
      HapticFeedback.mediumImpact();
    }
    f.pig.step(dt);
    _repaint.value++;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_bump);
    _repaint.dispose();
    super.dispose();
  }

  void _touched() => _last = frame.now;

  void _down(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null || _pointer != null) return;
    _pointer = e.pointer;
    final p = e.localPosition;
    _touched();
    final f = frame;
    for (var i = 0; i < 3; i++) {
      if ((p.dx - l.chipX(i)).abs() < 52 && (p.dy - l.chipY).abs() < 30) {
        f.held
          ..on = true
          ..x = p.dx
          ..y = p.dy - 30
          ..chip = i;
        HapticFeedback.lightImpact();
        _changed();
        return;
      }
    }
    if (p.dx > l.pigX &&
        p.dx < l.pigX + 340 &&
        p.dy > l.pigY &&
        p.dy < l.pigY + 800 * _M.scale) {
      f.pig.wv += 3.2;
      HapticFeedback.lightImpact();
    }
    _changed();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || !frame.held.on) return;
    _touched();
    frame.held
      ..x = e.localPosition.dx
      ..y = e.localPosition.dy - 30;
    _changed();
  }

  void _up(PointerEvent e) {
    final l = layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = null;
    final f = frame;
    if (!f.held.on) return;
    _touched();
    final x = e.localPosition.dx, y = e.localPosition.dy - 30;
    final over =
        (x - l.slotX).abs() < 120 && y > l.pigY - 80 && y < l.pigY + 160;
    f.held.on = false;
    if (over && !reducedMotion) {
      f.held
        ..dropAt = f.now
        ..fromX = x
        ..fromY = math.min(y, l.slotY - 30);
    } else if (over) {
      f.bonus += _M.chips[f.held.chip];
      f.bonusAt = f.now;
      f.plus = _M.chips[f.held.chip];
      HapticFeedback.mediumImpact();
    } else {
      f.held
        ..backAt = f.now
        ..fromX = x
        ..fromY = y;
    }
    _changed();
  }

  /// The chips' accessibility action: the coin drops into the slot.
  void _drop(int i) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    _touched();
    final f = frame;
    if (reducedMotion) {
      f.bonus += _M.chips[i];
      f.bonusAt = f.now;
      f.plus = _M.chips[i];
    } else {
      f.held
        ..on = false
        ..chip = i
        ..dropAt = f.now
        ..fromX = l.slotX
        ..fromY = l.slotY - 90;
    }
    _changed();
  }

  void _changed() {
    wake();
    _repaint.value++;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    dpr = media.devicePixelRatio;
    return ColoredBox(
      color: rgb(_bg),
      child: LayoutBuilder(
        builder: (context, box) {
          final next = GlassPiggySavingsLayout(
            box.maxWidth,
            box.maxHeight,
            media.padding.top,
            media.padding.bottom,
          );
          final l = layout != null && layout!.same(next)
              ? layout!
              : (layout = next);
          return Semantics(
            label: 'Lisbon trip savings goal',
            hint: 'Drag a coin from a chip into the piggy bank.',
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRect(child: CustomPaint(painter: _painter)),
                  ),
                  for (var i = 0; i < 3; i++)
                    Positioned(
                      left: l.chipX(i) - 50,
                      top: l.chipY - 22,
                      width: 100,
                      height: 44,
                      child: Semantics(
                        container: true,
                        button: true,
                        label: 'Add \$${_M.chips[i]} to the piggy bank',
                        onTap: () => _drop(i),
                        child: const SizedBox.expand(),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _GlassPiggySavingsPainter extends CustomPainter {
  _GlassPiggySavingsPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _GlassPiggySavingsState state;
  ui.FragmentShader? _shader;
  final _paint = Paint();
  final _fill = Paint();
  final _glow = Paint();
  final _shadow = Paint()
    ..color = const Color(0x80000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14);
  final _highlight = Paint()
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30 * .06 / 30);
  final _ring = Paint()..style = PaintingStyle.stroke;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _lip = Path();
  Object? _lipKey;
  Object? _glowKey;

  static final _disc = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(-1, -1),
      const Offset(.7, 1),
      [rgb(0xfff3b8), rgb(0xf0bf45), rgb(0xb57a1d)],
      const [0, .45, 1],
    );
  static final _faceFront = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(.8, .8),
      const Offset(-.8, -.8),
      [rgb(0xffe48f), rgb(0xdca031)],
    );
  static final _faceBack = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(.8, .8),
      const Offset(-.8, -.8),
      [rgb(0xf2c457), rgb(0xc98f27)],
    );

  static TextStyle _nunito(double size, Color color, {double tracking = 0}) =>
      TextStyle(
        fontFamily: _black,
        fontSize: size,
        color: color,
        letterSpacing: tracking,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static TextStyle _system(double size, Color color) =>
      TextStyle(fontFamily: systemFamily(size), fontSize: size, color: color);

  static double _systemHeight(double size) => size * 1.1934;

  static String _money(double v) {
    final s = (v + .5).floor().toString();
    final b = StringBuffer(r'$');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  void _drawCoin(Canvas c, GlassPiggySavingsCoin coin) {
    if (coin.alpha <= .01) return;
    final r = coin.radius, sx = math.max(.06, coin.flip.abs());
    final side =
        math.sqrt(math.max(0, 1 - sx * sx)) * r * .2 * (coin.flip < 0 ? -1 : 1);
    c.save();
    c.translate(coin.x, coin.y);
    _fill.color = rgb(0x9a6516, coin.alpha);
    c.drawOval(
      Rect.fromCenter(
        center: Offset(side, 0),
        width: 2 * r * sx,
        height: 2 * r,
      ),
      _fill,
    );
    if (side.abs() > .5) {
      c.drawRect(
        Rect.fromLTWH(math.min(0, side), -r, side.abs(), 2 * r),
        _fill,
      );
    }
    c.scale(sx * r, r);
    final a = Color.fromRGBO(255, 255, 255, coin.alpha);
    c.drawCircle(Offset.zero, 1, _disc..color = a);
    c.drawCircle(
      Offset.zero,
      .82,
      (coin.flip < 0 ? _faceBack : _faceFront)..color = a,
    );
    _ring
      ..color = rgb(0xb98222, .7 * coin.alpha)
      ..strokeWidth = math.max(.8, r * .05) / r;
    c.drawCircle(Offset.zero, .66, _ring);
    _highlight.color = rgb(0xFFFFFF, .45 * coin.alpha);
    c.drawOval(
      const Rect.fromLTWH(-30 * .62 / 30, -30 * .74 / 30, .62, .3),
      _highlight,
    );
    c.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    final f = state.frame, coin = state.coin..of(f, l), dpr = state.dpr;

    // Glow (unpremultiplied stops over the page), brighter as the coin lands.
    final gk = (l.w, l.pigY);
    if (_glowKey != gk) {
      _glow.shader = ui.Gradient.radial(
        Offset(l.w / 2, l.pigY + 140),
        330,
        [
          rgb(0x20d780, .78),
          rgb(0x0e824e, .42),
          rgb(0x052818, .12),
          rgb(_bg, 0),
        ],
        const [0, .38, .72, 1],
      );
      _glowKey = gk;
    }
    final pulse = f.t >= 2.5 ? math.exp(-math.max(0, f.t - 2.5) * 3) : 0.0;
    _glow.color = Color.fromRGBO(255, 255, 255, .8 + .2 * pulse);
    canvas.drawRect(Offset.zero & size, _glow);

    canvas.drawOval(Rect.fromLTWH(l.pigX + 50, l.pigY + 290, 250, 26), _shadow);

    // The pig.
    final sweep = _M.seg(f.t, 2.6, 3.7);
    final pos = _M.mix(l.pigX - 200, l.pigX + 340 + 300, sweep);
    final strength = sweep > 0 && sweep < 1
        ? .22 * math.sin(sweep * math.pi)
        : 0.0;
    final breathe = 1 + math.sin(2 * math.pi * 2 * f.t / _M.loop) * .006;
    final sx = (1 + f.pig.sq * .06) * breathe,
        sy = (1 - f.pig.sq * .08) * breathe;
    final angle = f.pig.wob * 6 * math.pi / 180;
    final fx = l.pigX + 170, fy = l.pigY + 800 * _M.scale - 20;
    final program = GlassPiggySavingsResources.program;
    final pig = GlassPiggySavingsResources.pig;
    if (program != null && pig != null) {
      final sh = _shader ??= program.fragmentShader();
      var i = 0;
      void set(double v) => sh.setFloat(i++, v);
      set(l.pigX);
      set(l.pigY);
      set(fx);
      set(fy);
      set(sx);
      set(sy);
      set(angle);
      set(pos);
      set(strength);
      sh.setImageSampler(0, pig, filterQuality: FilterQuality.low);
      _paint
        ..color = const Color(0xFFFFFFFF)
        ..shader = sh;
      canvas.drawRect(
        Rect.fromLTWH(l.pigX - 60, l.pigY - 70, 460, 420),
        _paint,
      );
    }

    // The coin inside the slot, clipped to the lip, in the pig's frame.
    if (coin.alpha > 0 && coin.clipped) {
      final key = (l.w, l.h, l.top, l.bottom);
      if (_lipKey != key) {
        final y0 = l.slotY + 6 * _M.scale * 2.6;
        _lip
          ..reset()
          ..moveTo(l.slotX - 80, -50)
          ..lineTo(l.slotX + 80, -50)
          ..lineTo(l.slotX + 80, y0 + 16)
          ..lineTo(l.slotX - 80, y0 - 16)
          ..close();
        _lipKey = key;
      }
      canvas.save();
      canvas.translate(fx, fy);
      canvas.translate(0, -120);
      canvas.rotate(angle);
      canvas.translate(0, 120);
      canvas.scale(sx, sy);
      canvas.translate(-fx, -fy);
      canvas.clipPath(_lip);
      _drawCoin(canvas, coin);
      canvas.restore();
    }
    if (coin.alpha > 0 && !coin.clipped) _drawCoin(canvas, coin);

    // Sparks from the slot.
    final since = math.max(
      f.t >= 2.5 ? f.t - 2.5 : -1.0,
      f.held.dropAt > 0 ? f.now - f.held.dropAt - .23 : -1.0,
    );
    if (since >= 0 && since < 1) {
      final o = 1 - _M.smooth(_M.seg(since, .35, .9));
      for (var i = 0; i < 16; i++) {
        final a = -math.pi / 2 + (_M.hash(i * 3.3) - .5) * 2.4;
        final v = 70 + _M.hash(i * 1.7) * 110,
            d = (1 - math.exp(-since * 4)) / 4;
        _fill.color = rgb(i % 3 == 0 ? 0xfff4c2 : 0xffd25c, o);
        canvas.drawCircle(
          Offset(
            l.slotX + math.cos(a) * v * d,
            l.slotY + math.sin(a) * v * d + 80 * since * since,
          ),
          1.4 + _M.hash(i.toDouble()) * 1.6,
          _fill,
        );
      }
    }

    // The head: label, total, progress bar, goal.
    final x0 = 24.0, w = l.w - 48;
    var y = l.top + 18;
    textPainter(
      'LISBON TRIP · SAVED SO FAR',
      _nunito(12, rgb(0x96f0be, .72), tracking: 1.4),
    ).paint(canvas, Offset(x0, y));
    y += 12 * 1.2 + 2;
    final total = f.total;
    final dip = f.dip;
    paintGroup(canvas, Rect.fromLTWH(x0 - 4, y - 4, w, 90), 1 - dip, () {
      textPainter(
        _money(total),
        _nunito(54, const Color(0xFFFFFFFF), tracking: -1),
      ).paint(canvas, Offset(x0, y + dip * 6));
    });
    y += (total + .5).floor() == 1236 ? _systemHeight(54) : 1.364 * 54;
    y += 14;
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(x0, y, w, 8),
      const Radius.circular(4),
    );
    _fill.color = rgb(0xFFFFFF, .1);
    canvas.drawRRect(bar, _fill);
    canvas.save();
    canvas.clipRRect(bar);
    _fill.color = rgb(0x3fe08f);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x0, y, w * _M.clamp(total / 2000), 8),
        const Radius.circular(4),
      ),
      _fill,
    );
    canvas.restore();
    y += 8 + 8 + 2 / 3;
    textPainter(
      'Goal \$2,000 · by June 14',
      _nunito(14, rgb(0xFFFFFF, .58)),
    ).paint(canvas, Offset(x0, y));

    // "+$20" rising from the slot.
    final k = f.floatK;
    if (k >= 0) {
      final o = math.sin(math.min(k * 1.4, 1) * math.pi);
      final plus = textPainter('+\$${f.plus}', _nunito(22, rgb(0xffd25c)));
      paintGroup(
        canvas,
        Rect.fromLTWH(l.slotX - 60, l.slotY - 130, 120, 100),
        o,
        () => plus.paint(
          canvas,
          Offset(l.slotX - plus.width / 2, l.slotY - 50 - _M.easeOut(k) * 60),
        ),
      );
    }

    // The chips.
    final hair = 1 / dpr;
    for (var i = 0; i < 3; i++) {
      final hot = i == 2;
      final cx = l.chipX(i), cy = l.chipY;
      canvas.save();
      if (f.held.on && f.held.chip == i) {
        canvas.translate(cx, cy);
        canvas.scale(.96);
        canvas.translate(-cx, -cy);
      }
      final pill = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, cy), width: 100, height: 44),
        const Radius.circular(22),
      );
      _fill.color = hot ? rgb(0x3fe08f, .16) : rgb(0xFFFFFF, .07);
      canvas.drawRRect(pill, _fill);
      _stroke
        ..strokeWidth = hair
        ..color = hot ? rgb(0x3fe08f, .6) : rgb(0xFFFFFF, .16);
      canvas.drawRRect(pill.deflate(hair / 2), _stroke);
      final label = textPainter(
        '+ \$${_M.chips[i]}',
        _system(16, const Color(0xFFFFFFFF)),
      );
      final left = cx - (16 + 8 + label.width) / 2;
      final ds = f.dot(i);
      if (ds > 0) {
        canvas.save();
        canvas.translate(left + 8, cy);
        canvas.scale(ds);
        _fill.color = rgb(0xf2bf45);
        canvas.drawCircle(Offset.zero, 8, _fill);
        _stroke
          ..strokeWidth = 2
          ..color = rgb(0xc98f27);
        canvas.drawCircle(Offset.zero, 7, _stroke);
        canvas.restore();
      }
      label.paint(canvas, Offset(left + 24, cy - label.height / 2));
      canvas.restore();
    }
    final hint = textPainter(
      'Drag a coin into the piggy',
      _system(13, rgb(0xFFFFFF, .45)),
    );
    hint.paint(canvas, Offset((l.w - hint.width) / 2, l.chipY + 34));

    // The receipt.
    final (ra, ry) = f.receipt;
    if (ra > .003) {
      final rect = Rect.fromCenter(
        center: Offset(l.w / 2, l.h - l.bottom - 35 + ry),
        width: l.w - 32,
        height: 58,
      );
      paintGroup(canvas, rect.inflate(2), ra, () {
        final rr = RRect.fromRectAndRadius(rect, const Radius.circular(18));
        _fill.color = rgb(0x0d2a1d);
        canvas.drawRRect(rr, _fill);
        _stroke
          ..strokeWidth = hair
          ..color = rgb(0x3fe08f, .45);
        canvas.drawRRect(rr.deflate(hair / 2), _stroke);
        final pad = 12 + hair;
        final cc = Offset(rect.left + pad + 16, rect.center.dy);
        _fill.color = rgb(0x3fe08f);
        canvas.drawCircle(cc, 16, _fill);
        final check = textPainter('✓', _system(17, rgb(_bg)));
        check.paint(canvas, cc - Offset(check.width / 2, check.height / 2));
        final x = rect.left + pad + 32 + 12;
        final h1 = _systemHeight(15), h2 = _systemHeight(12);
        final top = rect.center.dy - (h1 + 5 / 3 + h2) / 2;
        textPainter(
          '\$${f.plus} saved to Lisbon trip',
          _system(15, const Color(0xFFFFFFFF)),
        ).paint(canvas, Offset(x, top));
        textPainter(
          'Just now · from Everyday account',
          _system(12, rgb(0xFFFFFF, .55)),
        ).paint(canvas, Offset(x, top + h1 + 5 / 3));
      });
    }
  }

  @override
  bool shouldRepaint(_GlassPiggySavingsPainter old) => false;
}
