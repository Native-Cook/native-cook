import 'dart:math' as math;

import 'motion.dart';

typedef _G = PrismaticGeometry;

/// One closed-form channel: a content-eased tween or Reanimated's duration spring.
class PgChannel {
  PgChannel(
    this.from,
    this.to,
    this.start,
    double duration, [
    this.spring = false,
    this.velocity = 0,
  ]) : duration = math.max(.001, duration) {
    if (spring) {
      // The same duration-based spring as Reanimated: mass 4, energy 6e-9, perceptual duration * 1.5.
      final x = from - to, v = velocity, t = this.duration * 1.5;
      const m = 4.0, z = .8, threshold = 6e-9;
      double error(double k) {
        final w = math.sqrt(k / m) * z,
            e = math.exp(-w * t),
            a = x + (v + x * w) * t;
        final xx = a * e, vv = a * e * -w + (v + x * w) * e;
        return (k * xx * xx + m * vv * vv) /
                math.max(1e-30, k * x * x + m * v * v) -
            threshold;
      }

      var lo = 2.220446049250313e-16, hi = 8000.0;
      for (var i = 0; i < 100; i++) {
        final k = (lo + hi) / 2;
        if (error(k) > 0) {
          lo = k;
        } else {
          hi = k;
        }
      }
      stiffness = (lo + hi) / 2;
    }
  }

  final double from, to, start, duration, velocity;
  final bool spring;
  double stiffness = 0;

  (double, bool) sample(double now) {
    final t = math.max(0.0, now - start);
    if (!spring) {
      final p = _G.clamp(t / duration);
      return (_G.mix(from, to, _G.contentEase(p)), p >= 1);
    }
    const z = .8;
    final w = math.sqrt(stiffness / 4),
        wd = w * math.sqrt(1 - z * z),
        x = from - to;
    final displacement =
        math.exp(-z * w * t) *
        (x * math.cos(wd * t) +
            (velocity + z * w * x) / math.max(1e-8, wd) * math.sin(wd * t));
    final value = to + displacement;
    final crossed = (to > from && value >= to) || (to < from && value <= to);
    final done = crossed || t >= duration * 1.5 || (to - from).abs() < 1e-9;
    return (done ? to : value, done);
  }
}

/// PrismaticGameProfileMotion.swift: one elapsed-time owner. Gesture regrabs sample the presented
/// channels, never their targets. [now] is the widget's engine clock.
class PrismaticEngine {
  PgSource source = PgSource();
  PgFrame raw = PgFrame();
  double progress = 0, content = 0, tiltX = 0, tiltY = 0, opticalCatch = 0;
  int selected = 1;
  PgOrigin origin = const PgOrigin(196.5, 468, 164);
  int kind = 0;
  bool reduced = false, active = true, dragging = false;
  double target = 0;
  int generation = 0;
  void Function()? haptic;
  void Function()? onClose;

  bool autoPlay = false, manual = false;
  double? fixed;
  double now = 0, epoch = 0, carry = 0;
  PgChannel? _detail, _content, _rail, _tiltX, _tiltY;
  bool _closeAfterFade = false;
  double? _pulseStart;
  (double, double, double)? _pulseCarry; // value, start, duration
  bool _catchEligible = false;
  double? _materialStart;
  PgLight _releaseLight = const PgLight(), _grabLight = const PgLight();
  double _railOrigin = 1;
  bool _railFeedback = false;
  double _returnTarget = 0,
      _gestureProgress = 0,
      _gestureY = 0,
      _gestureRail = 1,
      _gestureX = 0;
  int session = 0;

  bool get channelsRunning =>
      _detail != null ||
      _content != null ||
      _rail != null ||
      _tiltX != null ||
      _tiltY != null ||
      _pulseStart != null ||
      _pulseCarry != null ||
      _materialStart != null;

  bool get wantsClock =>
      active &&
      ((!reduced && !manual && autoPlay && fixed == null) || channelsRunning);

  void configure({
    required bool autoPlay,
    required double? previewTime,
    required bool reduced,
    bool force = false,
  }) {
    final changed =
        this.autoPlay != autoPlay ||
        fixed != previewTime ||
        this.reduced != reduced;
    if (!changed && !force) return;
    this.autoPlay = autoPlay;
    fixed = previewTime;
    this.reduced = reduced;
    generation++;
    _cancelChannels();
    manual = false;
    kind = 0;
    target = 0;
    progress = 0;
    content = 0;
    carry = 0;
    epoch = now;
    raw = PgFrame(reduced: reduced);
    _render();
  }

  void advance(double timestamp) {
    if (!active) return;
    now = timestamp;
    var opened = false, closed = false;
    final rail = _rail;
    if (rail != null) {
      final (v, done) = rail.sample(now);
      raw.rail = _G.clamp(v, 0, 2);
      if (done) {
        _rail = null;
        _startMaterial(selected, _releaseLight);
        if (_railFeedback && !reduced) {
          _railFeedback = false;
          haptic?.call();
        }
      }
    }
    final detail = _detail;
    if (detail != null) {
      final (v, done) = detail.sample(now);
      progress = _G.clamp(v);
      if (done) {
        _detail = null;
        opened = target == 1;
        closed = target == 0;
      }
    }
    final contentChannel = _content;
    if (contentChannel != null) {
      final (v, done) = contentChannel.sample(now);
      content = _G.clamp(v);
      if (done) {
        _content = null;
        if (_closeAfterFade) {
          _closeAfterFade = false;
          _startDetail(0, 0);
        }
      }
    }
    final tx = _tiltX;
    if (tx != null) {
      final (v, done) = tx.sample(now);
      tiltX = v;
      if (done) _tiltX = null;
    }
    final ty = _tiltY;
    if (ty != null) {
      final (v, done) = ty.sample(now);
      tiltY = v;
      if (done) _tiltY = null;
    }
    if (opened) _finishOpening();
    if (closed) _finishClosing();
    final start = _pulseStart;
    final pc = _pulseCarry;
    if (start != null) {
      final age = now - start;
      if (age >= .35) {
        _pulseStart = null;
        opticalCatch = 0;
      } else {
        opticalCatch = age <= .09
            ? _G.contentEase(age / .09)
            : 1 - _G.contentEase((age - .09) / .26);
      }
    } else if (pc != null) {
      final t = (now - pc.$2) / math.max(.001, pc.$3);
      opticalCatch = pc.$1 * (1 - _G.contentEase(t));
      if (t >= 1) {
        _pulseCarry = null;
        opticalCatch = 0;
      }
    }
    _render();
  }

  void _render() {
    if (!manual) {
      final f = fixed;
      final t = f != null
          ? f % _G.loop
          : math.max(0.0, now - epoch + carry) % _G.loop;
      raw = (autoPlay || f != null)
          ? _G.gallery(t, reduced)
          : PgFrame(reduced: reduced);
      progress = raw.kind == 1 ? raw.panel : 0;
      kind = raw.kind;
      selected = _G.clamp(raw.rail.roundToDouble(), 0, 2).toInt();
      origin = _G.sourceBadge(1, 1, source);
      content = progress > 0 ? _G.content(raw.time, reduced) : 0;
      final (x, y) = _G.tilt(raw.time);
      tiltX = reduced ? 0 : x;
      tiltY = reduced ? 0 : y;
      opticalCatch = reduced || progress <= 0 ? 0 : _G.catchStrength(raw.time);
    } else if (!reduced && kind == 0) {
      final materialStart = _materialStart;
      if (dragging || _rail != null) {
        raw.light = _G.underFinger(raw.rail, _railOrigin, _grabLight);
      } else if (materialStart != null) {
        final duration = selected == 0 ? .45 : (selected == 1 ? .42 : .5),
            age = now - materialStart;
        if (age >= duration) {
          _materialStart = null;
          raw.light = const PgLight();
        } else {
          raw.light = _G.finiteLight(selected, age, duration, _releaseLight);
        }
      }
    }
    raw.reduced = reduced;
    raw.active = active && kind == 0;
    if (manual) raw.time = now;
    if (reduced) {
      raw.light = const PgLight();
      tiltX = 0;
      tiltY = 0;
      opticalCatch = 0;
    }
  }

  /// Re-renders without advancing (after a layout change).
  void refresh() => _render();

  void _cancelChannels() {
    _detail = null;
    _content = null;
    _rail = null;
    _tiltX = null;
    _tiltY = null;
    _pulseStart = null;
    _pulseCarry = null;
    _materialStart = null;
    _closeAfterFade = false;
    opticalCatch = 0;
    dragging = false;
  }

  void _takeOwnership(int newKind) {
    final wasGallery = !manual;
    final previousRaw = raw.copy(),
        previousProgress = progress,
        previousContent = content,
        previousCatch = opticalCatch;
    generation++;
    session = generation;
    manual = true;
    kind = newKind;
    _detail = null;
    _content = null;
    _rail = null;
    _tiltX = null;
    _tiltY = null;
    _closeAfterFade = false;
    _materialStart = null;
    if (newKind == 1) {
      if (wasGallery && previousRaw.kind == 1) {
        progress = previousProgress;
        content = previousContent;
        target = progress >= .5 ? 1 : 0;
        if (previousCatch > 0) {
          _pulseStart = null;
          _pulseCarry = (
            previousCatch,
            now,
            math.max(0.0, 6.15 - previousRaw.time),
          );
          opticalCatch = previousCatch;
        }
        _catchEligible = false;
      } else if (previousProgress <= 0) {
        origin = _G.sourceBadge(previousRaw.rail, selected, source);
        progress = 0;
        content = 0;
        target = 0;
        _catchEligible = !reduced;
        _pulseStart = null;
        _pulseCarry = null;
        opticalCatch = 0;
        tiltX = 0;
        tiltY = 0;
      }
    } else {
      _pulseStart = null;
      _pulseCarry = null;
      opticalCatch = 0;
      _catchEligible = false;
    }
    raw = previousRaw
      ..panel = 0
      ..kind = 0;
  }

  void openPlayer() {
    if (!active) return;
    _takeOwnership(1);
    target = 1;
    if (reduced) {
      progress = 1;
      _content = PgChannel(content, 1, now, .09 * (1 - content));
    } else {
      _startDetail(1, 0);
    }
  }

  void openStatistics() {
    if (!active) return;
    _takeOwnership(2);
    progress = 0;
    content = 0;
    target = 1;
    _detail = PgChannel(0, 1, now, reduced ? .001 : .26);
  }

  void close() {
    if (!active) return;
    if (!manual) _takeOwnership(kind);
    generation++;
    session = generation;
    dragging = false;
    target = 0;
    _pulseStart = null;
    _pulseCarry = null;
    opticalCatch = 0;
    _catchEligible = false;
    _tiltX = null;
    _tiltY = null;
    _detail = null;
    if (reduced || content > 0) {
      _closeAfterFade = true;
      _content = PgChannel(content, 0, now, .07 * content);
    } else {
      _startDetail(0, 0);
    }
  }

  void _startDetail(double to, double velocity) {
    target = to;
    _detail = PgChannel(
      progress,
      to,
      now,
      kind == 1 ? .3 : (to == 1 ? .26 : .2),
      kind == 1,
      velocity,
    );
    if (reduced) {
      progress = to;
      _detail = null;
      if (to == 0) _finishClosing();
    }
  }

  void _finishOpening() {
    if (kind == 1 && _catchEligible && !reduced && active) {
      _catchEligible = false;
      _pulseStart = now;
      opticalCatch = 0;
    }
    _content = PgChannel(content, 1, now, .09 * (1 - content));
  }

  void _finishClosing() {
    progress = 0;
    content = 0;
    kind = 0;
    raw
      ..panel = 0
      ..kind = 0
      ..light = const PgLight();
    tiltX = 0;
    tiltY = 0;
    opticalCatch = 0;
    onClose?.call();
  }

  void _startMaterial(int index, PgLight carry) {
    if (reduced) return;
    selected = index;
    _releaseLight = carry;
    _materialStart = now;
  }

  void select(int index, [double velocity = 0, bool feedback = true]) {
    if (!active) return;
    _takeOwnership(0);
    selected = math.max(0, math.min(2, index));
    _railFeedback = feedback;
    _railOrigin = raw.rail;
    _grabLight = raw.light;
    _releaseLight = raw.light;
    if (reduced) {
      raw.rail = selected.toDouble();
      raw.light = const PgLight();
    } else {
      _rail = PgChannel(raw.rail, selected.toDouble(), now, .4, true, velocity);
    }
  }

  void beginHorizontal(double x) {
    if (!active || kind != 0) return;
    _takeOwnership(0);
    dragging = true;
    _gestureRail = raw.rail;
    _gestureX = x;
    _railOrigin = raw.rail;
    _grabLight = raw.light;
  }

  void updateHorizontal(double x) {
    if (!active || !dragging || session != generation || kind != 0) return;
    if (!reduced)
      raw.rail = _G.clamp(_gestureRail - (x - _gestureX) / 146, 0, 2);
    selected = _G.clamp(raw.rail.roundToDouble(), 0, 2).toInt();
    _render();
  }

  void endHorizontal(double x, double velocity, bool cancelled) {
    if (!dragging || session != generation) return;
    dragging = false;
    final v = -velocity / 146,
        q = reduced ? _gestureRail - (x - _gestureX) / 146 : raw.rail;
    final index = _G
        .clamp((q + (cancelled ? 0 : v * .12)).roundToDouble(), 0, 2)
        .toInt();
    select(index, cancelled ? 0 : v, !cancelled);
  }

  void beginPull(double y, bool fromRail) {
    if (!active || reduced) return;
    final wasGallery = !manual,
        oldTarget = target,
        pullKind = fromRail ? 1 : kind;
    _takeOwnership(pullKind);
    _returnTarget = fromRail
        ? 0
        : (wasGallery ? (progress >= .5 ? 1 : 0) : oldTarget);
    _gestureProgress = fromRail ? 0 : progress;
    _gestureY = fromRail ? 0 : y;
    dragging = true;
    session = generation;
    if (fromRail) progress = _G.clamp(-y / 120);
    if (progress < .999) {
      content = 0;
      _content = null;
    } else if (content < 1) {
      _content = PgChannel(content, 1, now, .09 * (1 - content));
    }
  }

  void updatePull(double y) {
    if (!active || !dragging || session != generation || kind <= 0 || reduced)
      return;
    final old = progress;
    progress = _G.clamp(_gestureProgress - (y - _gestureY) / 120);
    if (progress < .999) {
      content = 0;
      _content = null;
    } else if (old < .999) {
      _content = PgChannel(content, 1, now, .09);
    }
  }

  void endPull(double velocityY, bool cancelled) {
    if (!dragging || session != generation || !active) return;
    dragging = false;
    final v = -velocityY / 120;
    final to = cancelled
        ? _returnTarget
        : (progress + v * .18 > .5 ? 1.0 : 0.0);
    _settle(to, cancelled ? 0 : v, !cancelled && to == 1 && _returnTarget == 0);
  }

  void _settle(double to, double velocity, bool feedback) {
    target = to;
    _content = null;
    if (to == 0 || progress < .999) content = 0;
    if (to == 0) {
      _pulseStart = null;
      _pulseCarry = null;
      opticalCatch = 0;
      _catchEligible = false;
    }
    if (reduced) {
      _startDetail(to, velocity);
    } else {
      _detail = PgChannel(progress, to, now, .3, true, velocity);
    }
    if (feedback && !reduced) haptic?.call();
  }

  void beginTilt() {
    if (!active || kind != 1) return;
    _takeOwnership(1);
    dragging = true;
    session = generation;
    _returnTarget = target;
    if (progress >= .999 && content < 1)
      _content = PgChannel(content, 1, now, .09 * (1 - content));
  }

  void updateTilt(double x, double y) {
    if (!active || !dragging || session != generation || reduced) return;
    tiltX = _G.clamp(x, -6, 6);
    tiltY = _G.clamp(y, -6, 6);
  }

  void endTilt(
    bool cancelled,
    double initialX,
    double initialY,
    double velocityX,
    double velocityY,
  ) {
    if (session != generation || !active) return;
    dragging = false;
    target = 1;
    _tiltX = PgChannel(
      tiltX,
      cancelled ? initialX : 0,
      now,
      .4,
      true,
      cancelled ? 0 : -velocityY / 90 * 6,
    );
    _tiltY = PgChannel(
      tiltY,
      cancelled ? initialY : 0,
      now,
      .4,
      true,
      cancelled ? 0 : velocityX / 90 * 6,
    );
  }

  void pauseForOverlay() {
    if (!manual) _takeOwnership(0);
    active = false;
    generation++;
    dragging = false;
  }

  void resumeAfterOverlay() {
    active = true;
    raw.light = const PgLight();
  }

  /// The Flutter port's return to the showcase: restarts the loop at t = 0 (the profile at rest).
  void restartShowcase() => configure(
    autoPlay: autoPlay,
    previewTime: fixed,
    reduced: reduced,
    force: true,
  );
}
