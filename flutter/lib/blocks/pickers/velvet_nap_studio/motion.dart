import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

/// Velvet Nap Studio: the authored 8 s lay, the brushed fields and the event driver (a port of
/// VelvetNapStudioMotion.swift and VelvetNapStudioDriver.swift / the Kotlin driver). Positions are
/// in the art's 307 × 274 pt space.
abstract final class VelvetNapStudioMath {
  static const double loop = 8;
  static const int side = 64;
  static const double width = 307, height = 274;

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      x < lo ? lo : (x > hi ? hi : x);
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * (3 - 2 * u);
  }

  static double segment(double t, double a, double b) =>
      smooth((t - a) / (b - a));
  static double inverseSmooth(double v) =>
      .5 - math.sin(math.asin(1 - 2 * clamp(v)) / 3);
  static double wrap(double a) => math.atan2(math.sin(a), math.cos(a));
  static double angle(double from, double to, double mix) =>
      from + wrap(to - from) * clamp(mix);
  static double hash(int value) {
    final x = math.sin((value + 42) * 12.9898) * 43758.5453;
    return x - x.floorToDouble();
  }

  static Offset bezier(double t) {
    final u = 1 - t;
    return Offset(
      u * u * u * 50 +
          3 * u * u * t * 106 +
          3 * u * t * t * 173 +
          t * t * t * 244,
      u * u * u * 203 +
          3 * u * u * t * 190 +
          3 * u * t * t * 78 +
          t * t * t * 65,
    );
  }

  /// The path's length (128 chords), as the shader and the authored lay read it.
  static final double pathLength = () {
    var length = 0.0;
    var previous = bezier(0);
    for (var i = 1; i <= 128; i++) {
      final p = bezier(i / 128);
      length += (p - previous).distance;
      previous = p;
    }
    return length;
  }();

  /// Per grid cell: arclength s, distance to the path, tangent angle, relaxation delay
  /// (the same numbers as Swift's `grid`, loaded from the Kotlin twin's `path.bin`).
  static Float32List grid = Float32List(side * side * 4);

  static double brightness(double a) =>
      1.03 + .45 * clamp((math.cos(a) * .8 - math.sin(a) * .6) / .85, -1, 1);

  static double authoredSample(int i, double time) {
    final t = time % loop;
    if (t <= 1 || t >= 7.55) return 1;
    final s = grid[i * 4], distance = grid[i * 4 + 1];
    final angle = grid[i * 4 + 2], delay = grid[i * 4 + 3];
    final taper =
        smooth((s * pathLength + 16) / 16) *
        smooth(((1 - s) * pathLength + 16) / 16);
    final band = (1 - segment(distance, 20, 33)) * taper;
    final reverseBand = (1 - segment(distance, 21, 34)) * taper;
    final forwardLead =
        math.sqrt(math.max(0, 33 * 33 - distance * distance)) / pathLength;
    final reverseLead =
        math.sqrt(math.max(0, 34 * 34 - distance * distance)) / pathLength;
    final forwardArrival = 1 + 1.76 * inverseSmooth(s - forwardLead);
    final reverseArrival = 3 + 1.76 * inverseSmooth(1 - s - reverseLead);
    final forward = segment(t, forwardArrival, forwardArrival + .09);
    final backward = segment(t, reverseArrival, reverseArrival + .09);
    final relaxation = 1 - segment(t, 5.75 + delay, 7.55);
    final bright = (brightness(angle) - 1) * band * forward;
    final dark = (brightness(angle + math.pi) - 1) * reverseBand * backward;
    return 1 + (bright * (1 - backward) + dark) * relaxation;
  }

  /// The brightness ratio of [frame] at grid cell [i].
  static double value(VelvetNapStudioFrame frame, int i) {
    var delta = (authoredSample(i, frame.time) - 1) * frame.authorWeight;
    for (var k = 0; k < frame.count; k++) {
      delta += (frame.fields[k]!.values[i] - 1) * frame.weights[k];
    }
    return 1 + delta * frame.strength;
  }

  static VelvetNapStudioField baked(VelvetNapStudioFrame frame) {
    final out = Float32List(side * side);
    for (var i = 0; i < out.length; i++) {
      out[i] = clamp(value(frame, i), 0, 2);
    }
    return VelvetNapStudioField(out);
  }

  /// The manual layers only: the analytic front is never quantized into a snapshot.
  static VelvetNapStudioField manualBaked(VelvetNapStudioFrame frame) {
    final manual = VelvetNapStudioFrame.copyOf(frame)..authorWeight = 0;
    return baked(manual);
  }

  static VelvetNapStudioFrame coalesced(VelvetNapStudioFrame frame) {
    if (frame.count < 3) return frame;
    final manual = VelvetNapStudioFrame.copyOf(frame)..authorWeight = 0;
    return VelvetNapStudioFrame(
      time: frame.time,
      authorWeight: frame.authorWeight * frame.strength,
    )..add(baked(manual), 1);
  }

  static double distance(Offset p, Offset a, Offset b) {
    final dx = b.dx - a.dx, dy = b.dy - a.dy, l = dx * dx + dy * dy;
    final u = l > 0
        ? clamp(((p.dx - a.dx) * dx + (p.dy - a.dy) * dy) / l)
        : 0.0;
    final x = p.dx - a.dx - dx * u, y = p.dy - a.dy - dy * u;
    return math.sqrt(x * x + y * y);
  }

  /// [field] with a stroke from [from] to [to] laid at [angle] (Swift's `stamped`; the stored lay
  /// angle and coverage are never read for drawing, so only the ratio is kept).
  static VelvetNapStudioField stamped(
    VelvetNapStudioField field,
    Offset from,
    Offset to,
    double angle,
    double width,
    VelvetNapStudioFrame baseline,
  ) {
    final out = Float32List.fromList(field.values);
    final r = width / 2, target = brightness(angle);
    for (var y = 0; y < side; y++) {
      for (var x = 0; x < side; x++) {
        final i = y * side + x;
        final d = distance(
          Offset(x * VelvetNapStudioMath.width / 63, y * height / 63),
          from,
          to,
        );
        final influence = 1 - segment(d, math.max(0, r - 7), r + 4);
        if (influence <= 0) continue;
        final authoredDelta =
            (authoredSample(i, baseline.time) - 1) *
            baseline.authorWeight *
            baseline.strength;
        final current = field.values[i] + authoredDelta;
        out[i] = clamp(field.values[i] + (target - current) * influence, 0, 2);
      }
    }
    return VelvetNapStudioField(out);
  }

  /// [from] blending towards [field] by [amount], written into [out] (no allocation).
  static void mixedInto(
    VelvetNapStudioFrame out,
    VelvetNapStudioFrame from,
    VelvetNapStudioField field,
    double amount,
  ) {
    final a = clamp(amount);
    out.setFrom(from);
    if (a == 0) return;
    if (a == 1) {
      out
        ..authorWeight = from.authorWeight * from.strength
        ..count = 0
        ..strength = 1
        ..add(field, 1);
      return;
    }
    out.authorWeight = from.authorWeight * from.strength;
    for (var k = 0; k < out.count; k++) {
      out.weights[k] *= (1 - a) * from.strength;
    }
    out
      ..add(field, a)
      ..strength = 1;
  }

  /// [out] (already holding a frame) fading back to rest, [elapsed] seconds into the 0.6 s recovery.
  static void recover(VelvetNapStudioFrame out, double elapsed) {
    if (elapsed >= .6) {
      out.rest();
    } else {
      out.strength *= 1 - smooth(elapsed / .6);
    }
  }
}

/// A 64 × 64 grid of brightness ratios (1 = untouched).
class VelvetNapStudioField {
  VelvetNapStudioField(this.values);
  final Float32List values;
  static final empty = VelvetNapStudioField(
    Float32List(VelvetNapStudioMath.side * VelvetNapStudioMath.side)
      ..fillRange(0, VelvetNapStudioMath.side * VelvetNapStudioMath.side, 1),
  );
}

/// The authored time plus up to four weighted manual fields.
class VelvetNapStudioFrame {
  VelvetNapStudioFrame({
    this.time = 0,
    this.authorWeight = 1,
    this.strength = 1,
  });

  VelvetNapStudioFrame.copyOf(VelvetNapStudioFrame o) {
    setFrom(o);
  }

  double time = 0, authorWeight = 1, strength = 1;
  final fields = List<VelvetNapStudioField?>.filled(4, null);
  final weights = Float64List(4);
  int count = 0;

  void add(VelvetNapStudioField field, double weight) {
    if (count == 4) return;
    fields[count] = field;
    weights[count] = weight;
    count++;
  }

  void setFrom(VelvetNapStudioFrame o) {
    time = o.time;
    authorWeight = o.authorWeight;
    strength = o.strength;
    count = o.count;
    for (var k = 0; k < 4; k++) {
      fields[k] = k < count ? o.fields[k] : null;
      weights[k] = k < count ? o.weights[k] : 0;
    }
  }

  void rest() {
    time = 0;
    authorWeight = 1;
    strength = 1;
    count = 0;
    fields.fillRange(0, 4, null);
  }

  void authored(double t) {
    rest();
    time = math.max(0.0, t) % VelvetNapStudioMath.loop;
  }
}

class VelvetNapStudioTint {
  VelvetNapStudioTint([this.r = 1, this.g = 1, this.b = 1]);
  double r, g, b;
  void setFrom(VelvetNapStudioTint o) {
    r = o.r;
    g = o.g;
    b = o.b;
  }

  bool same(VelvetNapStudioTint o) => r == o.r && g == o.g && b == o.b;
}

class VelvetNapStudioSession {
  VelvetNapStudioSession({
    required this.id,
    required this.from,
    required this.target,
    required this.stamp,
    required this.lastPoint,
    required this.lastTime,
    required this.angle,
  }) : samplePoint = lastPoint;

  final int id;
  VelvetNapStudioFrame from;
  VelvetNapStudioField? target;
  double stamp;
  bool settled = false;
  Offset lastPoint, samplePoint;
  double lastTime, angle;
}

/// Event state only: frame reads write into scratch frames and never accumulate motion.
class VelvetNapStudioDriver {
  static const colors = [
    0xC7BDA0, 0xA88444, 0x7C253E, 0x073C68, //
    0xD3A5AD, 0x438D97, 0x41485C, 0x737A43,
  ];
  static const names = [
    'Oat', 'Ochre', 'Claret', 'Midnight', //
    'Blush', 'Lagoon', 'Slate', 'Moss',
  ];
  static final _restAngle = math.atan2(-.6, .8);

  /// The fixed navy atlas recoloured to [index]'s fabric; every variant keeps the same grain.
  static VelvetNapStudioTint paletteTint(int index) {
    if (index == 3) return VelvetNapStudioTint();
    final c = colors[index];
    return VelvetNapStudioTint(
      ((c >> 16) & 255) / 255 / .028,
      ((c >> 8) & 255) / 255 / .235,
      (c & 255) / 255 / .408,
    );
  }

  double epoch = 0;
  VelvetNapStudioSession? session;
  VelvetNapStudioSession? eventSession;
  double eventDate = 0;
  VelvetNapStudioFrame? control;
  double controlDate = 0;
  VelvetNapStudioTint? _paletteFrom, _paletteTo;
  double _paletteDate = 0;
  VelvetNapStudioTint? frozenTint;
  VelvetNapStudioTint baseTint = VelvetNapStudioTint();
  bool isControlHeld = false;
  final rendered = VelvetNapStudioFrame();
  final renderedTint = VelvetNapStudioTint();
  bool hasRendered = false;
  int selected = 3, yards = 2;
  bool liked = false;
  double? addedAt;
  double lastAngle = _restAngle;
  double _ringFrom = 3, _ringDate = -100;
  int _ids = 0;

  void tintInto(double now, VelvetNapStudioTint out) {
    final frozen = frozenTint, from = _paletteFrom, to = _paletteTo;
    if (frozen != null) {
      out.setFrom(frozen);
    } else if (from != null && to != null) {
      final u = VelvetNapStudioMath.smooth(
        math.max(0, now - _paletteDate) / .18,
      );
      out
        ..r = from.r + (to.r - from.r) * u
        ..g = from.g + (to.g - from.g) * u
        ..b = from.b + (to.b - from.b) * u;
    } else {
      out.setFrom(baseTint);
    }
  }

  VelvetNapStudioTint _visibleTint(double now) {
    final out = VelvetNapStudioTint();
    if (hasRendered) {
      out.setFrom(renderedTint);
    } else {
      tintInto(now, out);
    }
    return out;
  }

  /// Where the selection ring sits (a 220 ms spring, damping 0.85).
  double ring(double now, bool reduced) {
    if (reduced) return selected.toDouble();
    final t = math.max(0.0, now - _ringDate);
    if (t >= .7) return selected.toDouble();
    const omega = 2 * math.pi / .22, damp = .85;
    final wd = omega * math.sqrt(1 - damp * damp);
    return selected +
        (_ringFrom - selected) *
            math.exp(-damp * omega * t) *
            (math.cos(wd * t) + damp * omega / wd * math.sin(wd * t));
  }

  void _freezeTint(VelvetNapStudioTint visible) {
    frozenTint = visible;
    baseTint = visible;
    _paletteFrom = _paletteTo = null;
  }

  void _resumeTint(
    VelvetNapStudioTint visible,
    VelvetNapStudioTint toward,
    double now,
  ) {
    frozenTint = null;
    baseTint = toward;
    if (visible.same(toward)) {
      _paletteFrom = _paletteTo = null;
    } else {
      _paletteFrom = visible;
      _paletteTo = toward;
      _paletteDate = now;
    }
  }

  void _heldInto(
    VelvetNapStudioFrame out,
    VelvetNapStudioSession s,
    double now,
    bool reduced,
  ) {
    final target = s.target;
    if (target == null) {
      out.setFrom(s.from);
      return;
    }
    VelvetNapStudioMath.mixedInto(
      out,
      s.from,
      target,
      reduced || s.settled
          ? 1
          : VelvetNapStudioMath.smooth(math.max(0, now - s.stamp) / .09),
    );
  }

  /// The frame shown at [now], written into [out].
  void frameInto(
    VelvetNapStudioFrame out,
    double now,
    bool autoPlay,
    bool reduced,
    double? preview,
  ) {
    if (preview != null) {
      reduced ? out.rest() : out.authored(preview);
      return;
    }
    final s = session;
    if (s != null) {
      _heldInto(out, s, now, reduced);
      return;
    }
    final c = control;
    if (c != null) {
      final age = math.max(0.0, now - controlDate);
      if (isControlHeld || age < 2) {
        out.setFrom(c);
      } else if (!reduced && age < 2.6) {
        out.setFrom(c);
        VelvetNapStudioMath.recover(out, age - 2);
      } else if (autoPlay && !reduced) {
        out.authored(age - 2.6);
      } else {
        out.rest();
      }
      return;
    }
    final e = eventSession;
    if (e != null) {
      final age = math.max(0.0, now - eventDate);
      if (age < 2) {
        _heldInto(out, e, now, reduced);
      } else if (age < 2.6 && !reduced) {
        _heldInto(out, e, eventDate + 2, reduced);
        VelvetNapStudioMath.recover(out, age - 2);
      } else if (autoPlay && !reduced) {
        out.authored(age - 2.6);
      } else {
        out.rest();
      }
      return;
    }
    if (autoPlay && !reduced) {
      out.authored(math.max(0, now - epoch));
    } else {
      out.rest();
    }
  }

  VelvetNapStudioFrame _snapshot(double now, bool autoPlay, bool reduced) {
    final out = VelvetNapStudioFrame();
    if (hasRendered) {
      out.setFrom(rendered);
    } else {
      frameInto(out, now, autoPlay, reduced, null);
    }
    return out;
  }

  /// A finger lands on the velvet at [p] (art points); returns the session id, or -1.
  int begin(Offset p, double now, double time, bool autoPlay, bool reduced) {
    if (session != null) return -1;
    final from = VelvetNapStudioMath.coalesced(
      _snapshot(now, autoPlay, reduced),
    );
    _freezeTint(_visibleTint(now));
    control = null;
    eventSession = null;
    final base = VelvetNapStudioMath.manualBaked(from);
    final target = VelvetNapStudioMath.stamped(base, p, p, lastAngle, 44, from);
    final id = ++_ids;
    session = VelvetNapStudioSession(
      id: id,
      from: from,
      target: target,
      stamp: now,
      lastPoint: p,
      lastTime: time,
      angle: lastAngle,
    );
    return id;
  }

  /// [time] is the pointer's own timestamp (seconds), used for speed and the 45 ms tangent filter.
  bool move(int id, Offset p, double now, double time, bool reduced) {
    final s = session;
    if (s == null || s.id != id || s.lastPoint == p) return false;
    final dx = p.dx - s.lastPoint.dx, dy = p.dy - s.lastPoint.dy;
    final dt = math.max(.001, time - s.lastTime);
    final speed = math.sqrt(dx * dx + dy * dy) / dt;
    s.angle = VelvetNapStudioMath.angle(
      s.angle,
      math.atan2(dy, dx),
      1 - math.exp(-dt / .045),
    );
    lastAngle = s.angle;
    s
      ..lastPoint = p
      ..lastTime = time;
    if ((p - s.samplePoint).distance >= 4) {
      final current = VelvetNapStudioFrame();
      _heldInto(current, s, now, reduced);
      final base = VelvetNapStudioMath.manualBaked(current);
      s.from = VelvetNapStudioFrame(
        time: current.time,
        authorWeight: current.authorWeight * current.strength,
      )..add(base, 1);
      s.target = VelvetNapStudioMath.stamped(
        base,
        s.samplePoint,
        p,
        s.angle,
        52 + math.min(14.0, speed * .02),
        s.from,
      );
      s
        ..samplePoint = p
        ..stamp = now
        ..settled = false;
    }
    return true;
  }

  bool finish(
    int id,
    Offset p,
    double now,
    double time,
    bool reduced, {
    bool cancelled = false,
  }) {
    if (session?.id != id) return false;
    if (!cancelled) move(id, p, now, time, reduced);
    final s = session!;
    session = null;
    if (isControlHeld) {
      final held = VelvetNapStudioFrame();
      hasRendered ? held.setFrom(rendered) : _heldInto(held, s, now, reduced);
      control = held;
      controlDate = now;
      eventSession = null;
    } else {
      eventSession = s;
      eventDate = now;
      _resumeTint(frozenTint ?? _visibleTint(now), paletteTint(selected), now);
    }
    return true;
  }

  void captureControl(double now, bool autoPlay, bool reduced) {
    final captured = _snapshot(now, autoPlay, reduced);
    final visible = _visibleTint(now);
    eventSession = null;
    final s = session;
    if (s != null) {
      s
        ..from = captured
        ..target = null
        ..stamp = now
        ..settled = true;
      control = null;
      _freezeTint(visible);
    } else {
      control = captured;
      controlDate = now;
      _resumeTint(visible, paletteTint(selected), now);
    }
  }

  void controlPressed(bool pressed, double now, bool autoPlay, bool reduced) {
    final visible = _visibleTint(now);
    isControlHeld = pressed;
    captureControl(now, autoPlay, reduced);
    if (pressed) _freezeTint(visible);
  }

  bool choose(int index, double now, bool autoPlay, bool reduced) {
    final visible = _visibleTint(now);
    captureControl(now, autoPlay, reduced);
    if (selected == index) return false;
    _ringFrom = ring(now, reduced);
    _ringDate = now;
    selected = index;
    if (session == null) _resumeTint(visible, paletteTint(index), now);
    return true;
  }

  void save(double now, bool autoPlay, bool reduced) {
    captureControl(now, autoPlay, reduced);
    addedAt = now;
  }

  bool confirmation(double now) {
    final a = addedAt;
    return a != null && math.max(0, now - a) < 1.2;
  }

  /// The accessibility action: one diagonal stroke across the middle, up or down the pile.
  void accessibleBrush(bool up, double now, bool autoPlay, bool reduced) {
    const p = Offset(153.5, 137);
    final from = VelvetNapStudioMath.coalesced(
      _snapshot(now, autoPlay, reduced),
    );
    final visible = _visibleTint(now);
    control = null;
    session = null;
    _resumeTint(visible, paletteTint(selected), now);
    final base = VelvetNapStudioMath.manualBaked(from);
    final target = VelvetNapStudioMath.stamped(
      base,
      p + const Offset(-45, 30),
      p + const Offset(45, -30),
      _restAngle + (up ? 0 : math.pi),
      58,
      from,
    );
    eventSession = VelvetNapStudioSession(
      id: -1,
      from: from,
      target: target,
      stamp: now,
      lastPoint: p,
      lastTime: 0,
      angle: 0,
    );
    eventDate = now;
  }

  /// Settles what has run its course; true when something changed.
  bool complete(double now, bool reduced) {
    var changed = false;
    if (_paletteFrom != null && now - _paletteDate >= .18) {
      _paletteFrom = _paletteTo = null;
      changed = true;
    }
    final s = session, e = eventSession;
    if (s != null && !s.settled && now - s.stamp >= .095) {
      s.settled = true;
      changed = true;
    }
    if (e != null && !e.settled && now - e.stamp >= .095) {
      e.settled = true;
      changed = true;
    }
    final duration = reduced ? 2.0 : 2.6;
    if (control != null && !isControlHeld && now - controlDate >= duration) {
      epoch = controlDate + duration;
      control = null;
      hasRendered = false;
      changed = true;
    }
    if (eventSession != null && now - eventDate >= duration) {
      epoch = eventDate + duration;
      eventSession = null;
      hasRendered = false;
      changed = true;
    }
    final a = addedAt;
    if (a != null && now - a >= 1.2) {
      addedAt = null;
      changed = true;
    }
    return changed;
  }

  /// Whether the next frame is needed: something animates, or a deadline is pending.
  bool moving(double now, bool autoPlay, bool reduced, double? preview) {
    if (preview != null) return false;
    if (_paletteFrom != null || (!reduced && now - _ringDate < .7)) return true;
    if (addedAt != null) return true;
    final s = session;
    if (s != null) return !s.settled;
    if (eventSession != null) return true;
    if (control != null) return !isControlHeld;
    return autoPlay && !reduced;
  }

  void clear(double now) {
    session = null;
    eventSession = null;
    control = null;
    _paletteFrom = _paletteTo = null;
    frozenTint = null;
    baseTint = paletteTint(selected);
    isControlHeld = false;
    addedAt = null;
    hasRendered = false;
    epoch = now;
    lastAngle = _restAngle;
    _ringFrom = selected.toDouble();
    _ringDate = -100;
  }
}
