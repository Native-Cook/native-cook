import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = GlowDialReminderMotion;

const _dir = 'lib/blocks/pickers/glow_dial_reminder';
const _regular = 'GlowDialReminderUrbanistRegular';
const _medium = 'GlowDialReminderUrbanistMedium';
const _doto = 'GlowDialReminderDotoBold';

/// The field shader (Swift's Metal colorEffect) and the grain tile.
class GlowDialReminderResources {
  static ui.FragmentProgram? field;
  static ui.Image? grain;
  static Future<void>? _loading;

  static bool get ready => field != null && grain != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    field = await ui.FragmentProgram.fromAsset('$_dir/field.frag');
    final data = await rootBundle.load('$_dir/assets/grain.png');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    grain = (await codec.getNextFrame()).image;
  }
}

/// A sleep-goal picker on a lilac card. The glow is a shader field: the ruler stirs it, then the pigment drains
/// down a vein into the dial and blooms back into the dot-matrix numeral.
///
/// [autoPlay] runs a 10 s film (the goal rises to 11, falls to 6, the reminder switches off and on, then back to
/// 8). A touch takes over: turn the dial, drag the ruler, flip the reminder or press Start tracking; 2 s after
/// the last touch the values spring back to rest and the film restarts. Reduce Motion: the rest frame, no film.
class GlowDialReminder extends StatefulWidget {
  const GlowDialReminder({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at one moment (seconds, taken `% loop`).
  final double? previewTime;

  static const double loop = GlowDialReminderMotion.loop;

  @override
  State<GlowDialReminder> createState() => GlowDialReminderState();
}

/// A value that animates between targets: a SwiftUI spring or an easeInOut, as a closed form of time.
class _Anim {
  _Anim(this.target) : _from = target;

  double target;
  double _from,
      _start = 0,
      _velocity = 0,
      _stiffness = 1,
      _damping = 1,
      _duration = 0;
  int _kind = 0; // 0 still, 1 spring, 2 easeInOut

  double value(double now) {
    final t = now - _start;
    switch (_kind) {
      case 1:
        if (t >
            springSettleTime(
              stiffness: _stiffness,
              damping: _damping,
              epsilon: 1e-5,
            ))
          return target;
        return spring(
          _from,
          target,
          t,
          velocity: _velocity,
          stiffness: _stiffness,
          damping: _damping,
        );
      case 2:
        return _from + (target - _from) * ease(Curves.easeInOut, t / _duration);
      default:
        return target;
    }
  }

  bool moving(double now) =>
      _kind == 1 &&
          now - _start <=
              springSettleTime(
                stiffness: _stiffness,
                damping: _damping,
                epsilon: 1e-5,
              ) ||
      _kind == 2 && now - _start <= _duration;

  double _speed(double now) => (value(now + 1e-4) - value(now - 1e-4)) / 2e-4;

  void set(double v) {
    target = _from = v;
    _kind = 0;
  }

  void springTo(double v, double now, double stiffness, double damping) {
    final from = value(now), velocity = moving(now) ? _speed(now) : 0.0;
    if (from == v && velocity == 0) return set(v);
    _from = from;
    _velocity = velocity;
    _start = now;
    target = v;
    _stiffness = stiffness;
    _damping = damping;
    _kind = 1;
  }

  void easeTo(double v, double now, double duration) {
    final from = value(now);
    if (from == v) return set(v);
    _from = from;
    _start = now;
    target = v;
    _duration = duration;
    _kind = 2;
  }
}

/// Rects of the scene in screen points (Swift positions everything from the screen's top at `scale`).
class _Layout {
  _Layout(Size size, double safeBottom) {
    final available = size.height - math.max(12, safeBottom);
    scale = math.max(
      .01,
      math.min(
        size.width / _M.width,
        math.min(available / 821, (available - 44) / 773),
      ),
    );
    width = _M.width * scale;
    height = size.height;
    left = (size.width - width) / 2;
    ctaHeight = math.max(44, 48 * scale);
    ctaY = available - 5 * scale - ctaHeight / 2;
  }

  late final double scale, width, height, left, ctaHeight, ctaY;

  Offset at(double x, double y) => Offset(left + x * scale, y * scale);
  Rect box(double cx, double cy, double w, double h) =>
      Rect.fromCenter(center: at(cx, cy), width: w * scale, height: h * scale);

  Rect get back => box(56, 99, 48, 48);
  Rect get toggle => box(307, 216, 90, 42);
  Rect get ruler => box(201, 520, 362, 70);
  Offset get dial => at(306, 680);
  double get dialRadius => 66 * scale;
  Rect get cta => Rect.fromCenter(
    center: Offset(left + 208 * scale, ctaY),
    width: 200 * scale,
    height: ctaHeight,
  );
  Rect get card => Rect.fromLTWH(
    left + 4 * scale,
    143 * scale,
    394 * scale,
    math.max(0, height - 143 * scale + 46 * scale),
  );
}

class GlowDialReminderState extends State<GlowDialReminder>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = GlowDialReminderFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _GlowPainter(this, _repaint);

  bool _automatic = true;
  double _loopT = 0;
  final _value = _Anim(8), _transfer = _Anim(0), _trackingK = _Anim(0);
  bool _enabled = true, _tracking = false, _touching = false;
  double? _returnAt, _restartAt, _dialAngle;
  double _dialRaw = 8, _startValue = 8;
  int? _pointer;
  int _target = 0; // 1 dial, 2 ruler, 3 toggle, 4 cta
  Offset _down = Offset.zero;
  _Layout? _layout;
  String _semantics = '';

  bool get automatic => _automatic;
  bool get _preview => widget.previewTime != null;
  bool get _plays => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _automatic = widget.autoPlay;
    if (!GlowDialReminderResources.ready) {
      GlowDialReminderResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    _present();
  }

  @override
  bool get moving =>
      !_preview &&
      (_automatic && _plays ||
          _touching ||
          _returnAt != null ||
          _restartAt != null ||
          _value.moving(now) ||
          _transfer.moving(now) ||
          _trackingK.moving(now));

  @override
  void onReducedMotion(bool reduced) {
    if (reduced) {
      _automatic = false;
      _value.set(8);
      _enabled = true;
      _transfer.set(0);
      _returnAt = _restartAt = null;
    } else if (widget.autoPlay) {
      _restartLoop();
    }
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (_automatic) {
      _loopT = (_loopT + dt) % _M.loop;
      if (_M.loop - _loopT < 1e-9) _loopT = 0;
    }
    final back = _returnAt;
    if (back != null && now >= back) {
      _returnAt = null;
      if (!_touching) {
        _value.springTo(8, back, _M.returnStiffness, _M.returnDamping);
        _transfer.springTo(0, back, _M.returnStiffness, _M.returnDamping);
        _enabled = true;
        _setTracking(false, back);
        _restartAt = back + _M.restartAfter;
      }
    }
    final restart = _restartAt;
    if (restart != null && now >= restart) {
      _restartAt = null;
      if (!_touching) _restartLoop();
    }
    _present();
  }

  void _restartLoop() {
    _loopT = 0;
    _value.set(8);
    _enabled = true;
    _transfer.set(0);
    _tracking = false;
    _trackingK.set(0);
    _automatic = widget.autoPlay && !reducedMotion;
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.film(preview, frame);
    } else if (_automatic) {
      _M.film(_loopT, frame);
    } else {
      _M.manual(
        frame,
        value: _value.value(now),
        enabled: _enabled,
        transfer: _transfer.value(now),
        tracking: _tracking,
        trackingShown: _trackingK.value(now),
      );
    }
    final shownEnabled = _automatic || _preview ? frame.off < .5 : _enabled;
    final key = '${_shownValue(frame.value)}|$shownEnabled|${frame.tracking}';
    if (key != _semantics) {
      _semantics = key;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  String _shownValue(double v) {
    // String(format: "%.2g", value)
    final s = v.toStringAsPrecision(2);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  bool get shownEnabled => _automatic || _preview ? frame.off < .5 : _enabled;

  @override
  void didUpdateWidget(GlowDialReminder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _restartLoop();
    _present();
    wake();
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  // MARK: actions (Swift's beginManual / setValue / scheduleReturn)

  void _beginManual() {
    _returnAt = _restartAt = null;
    if (!_automatic) return;
    _M.film(_loopT, frame);
    _value.set(frame.value);
    _enabled = frame.off < .5;
    _tracking = frame.tracking;
    _trackingK.set(_tracking ? 1 : 0);
    _transfer.set(frame.off);
    _startValue = frame.value;
    _automatic = false;
  }

  void _setValue(double raw, {required bool animated}) {
    final snapped = (raw.clamp(4.0, 12.0) * 4).roundToDouble() / 4;
    if (animated) {
      _value.springTo(snapped, now, _M.setStiffness, _M.setDamping);
    } else {
      _value.set(snapped);
    }
  }

  void _scheduleReturn() {
    if (!widget.autoPlay || reducedMotion || _preview) return;
    _returnAt = now + _M.quiet;
  }

  void _setTracking(bool on, double at) {
    _tracking = on;
    if (reducedMotion) {
      _trackingK.set(on ? 1 : 0);
    } else {
      _trackingK.easeTo(on ? 1 : 0, at, .24);
    }
  }

  void toggleReminder() {
    _beginManual();
    _enabled = !_enabled;
    _transfer.easeTo(_enabled ? 0 : 1, now, reducedMotion ? .2 : 1.2);
    HapticFeedback.selectionClick();
    _scheduleReturn();
    _present();
    wake();
  }

  void toggleTracking() {
    _beginManual();
    _setTracking(!_tracking, now);
    HapticFeedback.selectionClick();
    _scheduleReturn();
    _present();
    wake();
  }

  void _adjust(double delta) {
    _beginManual();
    _setValue(_value.target + delta, animated: !reducedMotion);
    _scheduleReturn();
    _present();
    wake();
  }

  // MARK: pointers

  void _onDown(PointerDownEvent e) {
    final l = _layout;
    if (_preview || _pointer != null || l == null) return;
    final p = e.localPosition;
    _target = l.cta.contains(p)
        ? 4
        : l.toggle.contains(p)
        ? 3
        : l.ruler.contains(p)
        ? 2
        : (p - l.dial).distance <= l.dialRadius
        ? 1
        : 0;
    if (_target == 0) return;
    _pointer = e.pointer;
    _down = p;
    if (_target == 1) {
      _beginManual();
      _dialRaw = _value.target;
      _dialAngle = null;
      _touching = true;
      _dialMove(p, l);
    } else if (_target == 2) {
      _beginManual();
      _startValue = _value.target;
      _touching = true;
    }
    _present();
    wake();
  }

  void _dialMove(Offset p, _Layout l) {
    final d = p - l.dial;
    final angle = math.atan2(d.dy, d.dx);
    final previous = _dialAngle ?? angle;
    final delta = math.atan2(
      math.sin(angle - previous),
      math.cos(angle - previous),
    );
    _dialAngle = angle;
    _dialRaw = (_dialRaw + delta * 180 / math.pi / 30).clamp(4.0, 12.0);
    _setValue(_dialRaw, animated: false);
  }

  void _onMove(PointerMoveEvent e) {
    final l = _layout;
    if (e.pointer != _pointer || l == null) return;
    if (_target == 1) {
      _dialMove(e.localPosition, l);
    } else if (_target == 2) {
      _setValue(
        _startValue - (e.localPosition.dx - _down.dx) / l.scale / 72,
        animated: false,
      );
    } else {
      return;
    }
    _present();
    wake();
  }

  void _onUp(PointerEvent e, {bool cancelled = false}) {
    final l = _layout;
    if (e.pointer != _pointer || l == null) return;
    _pointer = null;
    final target = _target;
    _target = 0;
    if (target == 1) {
      _setValue(_dialRaw, animated: !reducedMotion);
      _dialAngle = null;
      _touching = false;
      _scheduleReturn();
    } else if (target == 2) {
      _startValue = _value.target;
      _touching = false;
      _scheduleReturn();
    } else if (!cancelled &&
        target == 3 &&
        l.toggle.contains(e.localPosition)) {
      toggleReminder();
    } else if (!cancelled && target == 4 && l.cta.contains(e.localPosition)) {
      toggleTracking();
    }
    _present();
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final old = _layout;
        final l =
            old != null &&
                old.height == size.height &&
                old.left * 2 + old.width == size.width
            ? old
            : _Layout(size, bottom);
        _layout = l;
        _painter.layout = l;
        final value = '${_shownValue(frame.value)} hours';
        final enabled = shownEnabled;
        final tracking = frame.tracking;
        final up = math.min(12.0, _value.target + .25),
            down = math.max(4.0, _value.target - .25);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: (e) => _onUp(e, cancelled: true),
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Sleep goal reminder',
                  hint:
                      'Turn the dial or drag the ruler to set your sleep goal',
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned.fromRect(
                rect: l.back,
                child: Semantics(
                  button: true,
                  label: 'Back',
                  container: true,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: l.toggle,
                child: Semantics(
                  container: true,
                  button: true,
                  toggled: enabled,
                  label: 'Reminder',
                  value: enabled ? 'On' : 'Off',
                  onTap: _preview ? null : toggleReminder,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: l.ruler,
                child: Semantics(
                  container: true,
                  label: 'Duration ruler',
                  value: value,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: Rect.fromCircle(center: l.dial, radius: l.dialRadius),
                child: Semantics(
                  container: true,
                  label: 'Sleep goal',
                  value: value,
                  hint: 'Rotate to change the sleep duration',
                  increasedValue: '${_shownValue(up)} hours',
                  decreasedValue: '${_shownValue(down)} hours',
                  onIncrease: _preview ? null : () => _adjust(.25),
                  onDecrease: _preview ? null : () => _adjust(-.25),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: l.cta,
                child: Semantics(
                  container: true,
                  button: true,
                  label: tracking ? 'Tracking' : 'Start tracking',
                  onTap: _preview ? null : toggleTracking,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.state, Listenable repaint) : super(repaint: repaint);

  final GlowDialReminderState state;
  _Layout? layout;
  ui.FragmentShader? _field;
  ImageShader? _grainShader;
  final _caps = <(bool, double), Shader>{};
  final _fill = Paint()..isAntiAlias = true;
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _round = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  final _grain = Paint()..blendMode = BlendMode.overlay;
  final _shadow = Paint(), _layer = Paint();
  final _path = Path();
  final _styles = <(double, Color, String), TextStyle>{};

  TextStyle _style(String family, double size, Color color) =>
      _styles[(size, color, family)] ??= TextStyle(
        fontFamily: family,
        fontSize: size,
        color: color,
      );

  void _centred(
    Canvas canvas,
    String text,
    String family,
    double size,
    Color color,
    Offset at,
  ) {
    final p = textPainter(text, _style(family, size, color));
    p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    if (l == null) return;
    final f = state.frame;
    canvas.drawRect(Offset.zero & size, _fill..color = _M.page);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(l.left, 0, l.width, l.height));
    _header(canvas, l);
    _card(canvas, l, f);
    _labels(canvas, l, f);
    _dots(canvas, l, f);
    _ruler(canvas, l, f);
    _knob(canvas, l, f);
    _toggle(canvas, l, f);
    _cta(canvas, l, f);
    canvas.restore();
  }

  void _header(Canvas canvas, _Layout l) {
    final s = l.scale, c = l.at(56, 99);
    canvas.drawCircle(c, 24 * s, _fill..color = _M.header);
    // SF Symbol arrow.left, 18 pt medium.
    final w = 7.4 * s, arm = 5.6 * s;
    _path
      ..reset()
      ..moveTo(c.dx + w, c.dy)
      ..lineTo(c.dx - w, c.dy)
      ..moveTo(c.dx - w + arm, c.dy - arm)
      ..lineTo(c.dx - w, c.dy)
      ..lineTo(c.dx - w + arm, c.dy + arm);
    canvas.drawPath(
      _path,
      _round
        ..color = _M.title
        ..strokeWidth = 1.9 * s,
    );
    _centred(
      canvas,
      'Complete setup',
      _regular,
      24 * s,
      _M.title,
      l.at(185, 99),
    );
  }

  void _card(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale, rect = l.card;
    final shape = RSuperellipse.fromRectAndRadius(
      rect,
      Radius.circular(46 * s),
    );
    canvas.save();
    canvas.clipRSuperellipse(shape);
    final program = GlowDialReminderResources.field;
    if (program == null) {
      canvas.drawRect(rect, _fill..color = rgb(0xC8A1C0));
    } else {
      final shader = _field ??= program.fragmentShader();
      shader
        ..setFloat(0, 197 * s)
        ..setFloat(1, 257 * s)
        ..setFloat(2, (.62 + .095 * (f.value - 4)) * f.pool)
        ..setFloat(3, f.shear)
        ..setFloat(4, f.ring)
        ..setFloat(5, f.off)
        ..setFloat(6, f.plug)
        ..setFloat(7, f.ember);
      canvas.save();
      canvas.translate(rect.left, rect.top);
      canvas.drawRect(
        Offset.zero & rect.size,
        _fill
          ..color = const Color(0xFFFFFFFF)
          ..shader = shader,
      );
      _fill.shader = null;
      final grain = GlowDialReminderResources.grain;
      if (grain != null) {
        _grain
          ..color = const Color(0xFFFFFFFF).withValues(alpha: .055)
          ..shader = _grainShader ??= ImageShader(
            grain,
            TileMode.repeated,
            TileMode.repeated,
            Matrix4.identity().storage,
          );
        canvas.drawRect(Offset.zero & rect.size, _grain);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  void _labels(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale;
    _centred(canvas, 'Reminder', _regular, 24 * s, _M.inkCold, l.at(112, 216));
    _centred(
      canvas,
      'hours',
      _medium,
      15 * s,
      f.off > .5 ? _M.inkCold : _M.inkSoft,
      l.at(201, 485),
    );
    _centred(canvas, 'tue', _medium, 15 * s, _M.inkCold, l.at(65, 664));
    _centred(canvas, '25', _doto, 22 * s, _M.inkCold, l.at(65, 700));

    // The mini clock: two pies and the bedtime.
    canvas.drawCircle(l.at(135, 684), 15 * s, _fill..color = _M.hourPie);
    canvas.drawCircle(
      l.at(135, 722),
      15 * s,
      _fill..color = f.off > .5 ? _M.pieCold : _M.minutePie,
    );
    final (hour, minute) = _M.bedtime(f.value);
    final h = textPainter('$hour', _style(_medium, 16 * s, _M.inkCold));
    final m = textPainter(
      minute.toString().padLeft(2, '0'),
      _style(_medium, 16 * s, _M.inkCold),
    );
    final w = math.max(h.width, m.width), total = h.height + 4 * s + m.height;
    final c = l.at(180, 703);
    h.paint(canvas, Offset(c.dx - w / 2, c.dy - total / 2));
    m.paint(canvas, Offset(c.dx - w / 2, c.dy - total / 2 + h.height + 4 * s));

    // The ruler's marker and the page dots.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        l.box(201, 522, 2.5, 34),
        Radius.circular(1.25 * s),
      ),
      _fill..color = _M.marker,
    );
    canvas.drawCircle(
      l.at(190.5, 606),
      2.5 * s,
      _fill..color = const Color(0xFFFFFFFF),
    );
    for (final x in const [198.5, 205.5, 212.5]) {
      canvas.drawCircle(l.at(x, 606), 1.5 * s, _fill..color = _M.pageDotOff);
    }
  }

  void _dots(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale;
    final text = '${f.value.round().clamp(4, 12)}';
    final pitch = 12.04 * s, dot = 9.24 * s;
    final glyph = 4 * pitch + dot;
    final cx = l.left + l.width / 2, cy = 400 * s;
    final start = cx - (text.length == 1 ? glyph : glyph * 1.72) / 2;
    final angle = .09 * f.shear, ca = math.cos(angle), sa = math.sin(angle);
    final hollow = f.off > .45;
    if (hollow) {
      _stroke
        ..color = _M.inkCold.withValues(alpha: .78)
        ..strokeWidth = math.max(1, 1.35 * s);
    } else {
      _fill.color = _M.dot.withValues(alpha: .94);
    }
    for (var i = 0; i < text.length; i++) {
      final base = start + i * glyph * 1.72;
      final cells = _M.digits[text[i]]!;
      for (var k = 0; k < cells.length; k += 2) {
        final x = base + cells[k] * pitch + dot / 2;
        final y = 359.3 * s + cells[k + 1] * pitch + dot / 2;
        final dx = x - cx, dy = y - cy;
        final p = Offset(cx + dx * ca - dy * sa, cy + dx * sa + dy * ca);
        canvas.drawCircle(p, dot / 2, hollow ? _stroke : _fill);
      }
    }
  }

  void _ruler(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale;
    _stroke
      ..color = f.off > .5
          ? _M.inkCold.withValues(alpha: .52)
          : _M.tick.withValues(alpha: .62)
      ..strokeWidth = 2 * s;
    for (var i = -120; i <= 120; i++) {
      final x = 201 + i * 6 - (f.value - 8) * 72;
      if (x < 77 || x > 328) continue;
      final double height = i % 4 == 0 ? 26 : 16;
      canvas.drawLine(l.at(x, 535), l.at(x, 535 - height), _stroke);
    }
  }

  void _knob(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale, c = l.at(306, 680);
    final angle = (f.value - 8) * 30 * math.pi / 180;
    _stroke.strokeWidth = 2 * s;
    final lit = f.ember > .1 ? (f.ember * 36).toInt() : 0;
    for (var i = 0; i < 36; i++) {
      final a = i * 2 * math.pi / 36 + angle;
      final r0 = 50 * s, r1 = (i % 3 == 0 ? 63 : 58) * s;
      final sn = math.sin(a), cs = math.cos(a);
      _stroke.color = i < lit ? _M.tickHold : _M.knobTick;
      canvas.drawLine(
        Offset(c.dx + sn * r0, c.dy - cs * r0),
        Offset(c.dx + sn * r1, c.dy - cs * r1),
        _stroke,
      );
    }
    canvas.drawCircle(
      c,
      (35 + 15 * f.ember) * s,
      _fill..color = _M.halo.withValues(alpha: .25 + .45 * f.ember),
    );
    final cap = Rect.fromCircle(center: c, radius: 32 * s);
    final hot = f.ember > .15;
    // Built once per look and scale, about the cap's centre.
    _fill.shader = _caps[(hot, s)] ??= ui.Gradient.linear(
      Offset(-24 * s, -27 * s),
      Offset(32 * s, 32 * s),
      hot ? [_M.ember0, _M.ember1] : [_M.capLight, _M.capShade],
    );
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.drawOval(cap.shift(-c), _fill..color = const Color(0xFFFFFFFF));
    canvas.restore();
    _fill.shader = null;
    canvas.drawOval(
      cap.deflate(s),
      _stroke
        ..color = _M.capLight.withValues(alpha: .9)
        ..strokeWidth = s,
    );
    final sn = math.sin(angle), cs = math.cos(angle);
    canvas.drawLine(
      Offset(c.dx + sn * 17 * s, c.dy - cs * 17 * s),
      Offset(c.dx + sn * 28 * s, c.dy - cs * 28 * s),
      _round
        ..color = hot ? _M.slitHold : _M.slitOn
        ..strokeWidth = 3 * s,
    );
  }

  void _toggle(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale, r = l.toggle, on = state.shownEnabled;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
      _fill..color = on ? _M.trackOn : _M.trackOff,
    );
    _centred(
      canvas,
      on ? 'On' : 'Off',
      _medium,
      13 * s,
      on ? _M.toggleLabel : _M.ctaGlyph,
      r.center + Offset(on ? -17 * s : 17 * s, 0),
    );
    final thumb = r.center + Offset(on ? 26 * s : -26 * s, 0);
    _shadow
      ..color = _M.capShadow.withValues(alpha: .3)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.5 * s);
    canvas.drawCircle(thumb + Offset(0, 1.5 * s), 15 * s, _shadow);
    canvas.drawCircle(thumb, 15 * s, _fill..color = _M.thumb);
  }

  void _cta(Canvas canvas, _Layout l, GlowDialReminderFrame f) {
    final s = l.scale, r = l.cta, k = f.trackingShown;
    canvas.drawRRect(
      RRect.fromRectAndRadius(r, Radius.circular(r.height / 2)),
      _fill..color = _M.mix(_M.cta, _M.ctaOn, k),
    );
    _ctaLabel(canvas, l, 'Start tracking', 1 - k);
    _ctaLabel(canvas, l, 'Tracking', k);
    final disc = Offset(r.left + 178 * s, r.center.dy);
    canvas.drawCircle(disc, 17 * s, _fill..color = _M.ctaDisc);
    final unit = s;
    Offset point(double x, double y) =>
        Offset(disc.dx + unit * x, disc.dy + unit * y);
    _path
      ..reset()
      ..moveTo(point(-6, 0).dx, point(-6, 0).dy);
    final a = point(6 - 7.5 * k, 4.5 * k), b = point(6 + k, -5 * k);
    _path
      ..lineTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    if (k < 1) {
      final top = point(0, -6 * (1 - k)), bottom = point(0, 6 * (1 - k));
      _path
        ..moveTo(top.dx, top.dy)
        ..lineTo(bottom.dx, bottom.dy);
    }
    canvas.drawPath(
      _path,
      _round
        ..color = _M.ctaGlyph
        ..strokeWidth = 2 * s,
    );
  }

  void _ctaLabel(Canvas canvas, _Layout l, String text, double alpha) {
    if (alpha <= 0) return;
    final p = textPainter(text, _style(_medium, 14 * l.scale, _M.ink));
    final at = Offset(
      l.cta.left + 32 * l.scale,
      l.cta.center.dy - p.height / 2,
    );
    if (alpha >= 1) {
      p.paint(canvas, at);
    } else {
      canvas.saveLayer(
        at & p.size,
        _layer..color = Color.fromRGBO(255, 255, 255, alpha),
      );
      p.paint(canvas, at);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_GlowPainter oldDelegate) => false;
}
