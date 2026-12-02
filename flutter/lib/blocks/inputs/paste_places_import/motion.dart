import 'dart:math' as math;

import 'theme.dart';

typedef PpiSpring = ({double omega, double zeta});
typedef PpiPress = ({double down, double up});

/// Every value on screen is a pure function of the loop time `t` (0 <= t < loop); t = loop equals
/// t = 0. `PastePlacesImportMotion.swift`, value for value.
abstract final class PpiMotion {
  static const loop = 10.0;
  static const filledAt = 2.05;
  static const foundAtTime = 5.75;
  static const resetAt = 7.32;
  static const restAgain = 8.72;
  static const pasteAt = .9;
  static const startAt = 2.4;
  static const resumeAfter = 2.0;
  static const reducedFade = .1;

  static const PpiPress pastePress = (down: .8, up: .9);
  static const PpiPress startPress = (down: 2.2, up: 2.33);
  static const PpiPress closePress = (down: 7.2, up: 7.32);
  static const pressDown = .1;
  static const pressUp = .14;
  static const pressScale = .97;
  static const closeScale = .86;
  static const closeDim = .45;
  static const pressIn = .110;
  static const pressOut = .160;

  static const fanOut = (.9, 1.22);
  static const fanBack = (1.3, 1.8);

  /// (rotation deg, x pt, y pt, scale) at full fan.
  static const fans = <String, (double, double, double, double)>{
    'notes': (-8, -9, -3, 1),
    'doc': (8, 9, -2, 1),
    'chat': (0, 0, -6, 1.04),
  };

  static const placeholderOut = (.92, 1.04);
  static const noteInStart = .98;
  static const noteInStagger = .07;
  static const noteInDuration = .34;
  static const noteInRise = 8.0;
  static const countInStart = 1.05;
  static const countInDuration = .8;
  static const countInStagger = .08;
  static const countOutStart = 7.72;
  static const countOutDuration = .5;
  static const countOutStagger = .05;
  static const fillIn = (1.5, 1.95);
  static const fillOut = (7.5, 7.9);

  static const scanStart = 2.4;
  static const scanDuration = .9;
  static const scanFade = .1;

  static const highlightDuration = .22;
  static const liftDelay = .12;
  static const wordDim = .5;
  static const cityLineDuration = .25;
  static const tipLineT = (.05, .42);
  static const resetTipLine = (7.4, 7.6);

  static const hoverRise = 8.0;
  static const hoverGrow = .04;
  static const hoverPill = .14;
  static const PpiSpring hoverSpring = (omega: 13, zeta: .72);

  // The fold.
  static const foldPanels = 4;
  static const foldMaxDeg = 84.0;
  static const foldPerspective = 640.0;
  static const foldClose = (3.5, 3.88);
  static const foldOpen = (3.88, 4.6);
  static const foldReclose = (7.72, 8.08);
  static const foldReopen = (8.08, 8.72);
  static const foldSettle = .16;
  static const PpiSpring foldSpring = (omega: 11, zeta: .55);
  static const foldShadeDown = .28;
  static const foldShadeUp = .06;
  static const foldDir = 1.0;
  static const foldShadowY = 6.0;
  static const foldShadowBlur = 10.0;
  static const foldShadowOpacity = .16;
  static const foldMargin = 28.0;

  // Chips fly to the map and drop as pins.
  static const flyStart0 = 4.02;
  static const flyStagger = .09;
  static const PpiSpring flySpring = (omega: 9.5, zeta: .78);
  static const flyArc = 34.0;
  static const flyGrow = .06;
  static const flyTilt = 4.0;
  static const flyDropAfter = .38;
  static const dropHeight = 24.0;
  static const dropFall = .17;
  static const dropBounces = [.12, .03];
  static const dropSquashX = .07;
  static const dropSquashY = .12;
  static const dropSquashDecay = .06;
  static const routeDraw = (5.0, 5.7);
  static const routeRetract = (7.32, 7.56);
  static const popStart = 7.34;
  static const popStagger = .04;
  static const popDur = .2;
  static const popRise = 6.0;
  static const popShrink = .2;
  static const dotIn = .2;
  static const shadowAir = .05;
  static const shadowGround = .22;
  static const shadowRest = .14;

  static const labelOut = .12;
  static const labelGap = .06;
  static const labelIn = .18;
  static const labelShift = 6.0;
  static const labelBackAt = 7.36;
  static const countRoll = .24;

  static const quiet = [(0.0, .79), (5.72, 7.19), (8.74, loop)];

  static final List<double> passes = [
    for (var i = 0; i < PpiTheme.noteLines.length; i++)
      passAt(
        (PpiTheme.noteFirstBaseline +
                i * PpiTheme.notePitch -
                .3 * PpiTheme.noteSize * 3 -
                PpiTheme.scanTop) /
            (PpiTheme.scanBottom - PpiTheme.scanTop),
      ),
  ];
  static double get cityPass => passes[0];
  static final List<double> placePasses = passes.sublist(1);
  static final int places = placePasses.length;
  static final double lastLand = impactAt(places - 1);

  static double normalized(double time) => ((time % loop) + loop) % loop;

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double segment(double time, double start, double end) =>
      clamp((time - start) / (end - start));
  static double lerp(double from, double to, double p) =>
      from + (to - from) * p;

  static double bezier(
    double progress,
    double x1,
    double y1,
    double x2,
    double y2,
  ) {
    final x = clamp(progress);
    if (x == 0 || x == 1) return x;
    var low = 0.0, high = 1.0;
    for (var i = 0; i < 18; i++) {
      final v = (low + high) / 2;
      final inv = 1 - v;
      final at = 3 * inv * inv * v * x1 + 3 * inv * v * v * x2 + v * v * v;
      if (at < x) {
        low = v;
      } else {
        high = v;
      }
    }
    final v = (low + high) / 2;
    final inv = 1 - v;
    return 3 * inv * inv * v * y1 + 3 * inv * v * v * y2 + v * v * v;
  }

  static double easeOut(double p) => bezier(p, .23, 1, .32, 1);
  static double easeInOut(double p) => bezier(p, .77, 0, .175, 1);

  /// A damped spring from 0 to 1, [tau] seconds after it starts (closed form).
  static double spring(double tau, PpiSpring s) {
    if (tau <= 0) return 0;
    final damped = s.omega * math.sqrt(1 - s.zeta * s.zeta);
    final envelope = math.exp(-s.zeta * s.omega * tau);
    final value =
        1 -
        envelope *
            (math.cos(damped * tau) +
                (s.zeta * s.omega / damped) * math.sin(damped * tau));
    return envelope < 1e-4 ? 1 : value;
  }

  static double press(double time, PpiPress interval) {
    if (time < interval.down || time > interval.up + pressUp) return 0;
    if (time < interval.up) {
      return easeOut(segment(time, interval.down, interval.down + pressDown));
    }
    return 1 - easeOut(segment(time, interval.up, interval.up + pressUp));
  }

  static double fan(double time) =>
      easeOut(segment(time, fanOut.$1, fanOut.$2)) -
      easeInOut(segment(time, fanBack.$1, fanBack.$2));

  static double noteLine(double time, int index) {
    if (time >= resetAt) return 0;
    final start = noteInStart + index * noteInStagger;
    return easeOut(segment(time, start, start + noteInDuration));
  }

  static double placeholder(double time) {
    if (time >= resetAt) return 1;
    return 1 - segment(time, placeholderOut.$1, placeholderOut.$2);
  }

  static double count(double time) {
    if (time < countOutStart) {
      return segment(time, countInStart, countInStart + countInDuration);
    }
    return 1 - segment(time, countOutStart, countOutStart + countOutDuration);
  }

  static double slot(
    double master,
    int index,
    int count,
    double span,
    double stagger,
  ) {
    final fromRight = count - 1 - index;
    final duration = 1 - (count - 1) * stagger / span;
    return easeOut(clamp((master - fromRight * stagger / span) / duration));
  }

  static double fill(double time) {
    if (time < fillOut.$1)
      return easeInOut(segment(time, fillIn.$1, fillIn.$2));
    return 1 - easeInOut(segment(time, fillOut.$1, fillOut.$2));
  }

  static (double, double) scan(double time) {
    final progress = segment(time, scanStart, scanStart + scanDuration);
    final opacity = math.min(
      segment(time, scanStart, scanStart + scanFade),
      1 -
          segment(
            time,
            scanStart + scanDuration - scanFade,
            scanStart + scanDuration,
          ),
    );
    return (progress, opacity);
  }

  static double passAt(double fraction) => scanStart + fraction * scanDuration;
  static double highlight(double time, double pass) =>
      easeOut(segment(time, pass, pass + highlightDuration));
  static double cityLine(double time) =>
      easeOut(segment(time, cityPass, cityPass + cityLineDuration));

  static double tipLine(double time) {
    if (time >= resetTipLine.$1) {
      return 1 - easeOut(segment(time, resetTipLine.$1, resetTipLine.$2));
    }
    return easeOut(
      segment(time, cityPass + tipLineT.$1, cityPass + tipLineT.$2),
    );
  }

  static double word(double time, double pass) {
    final lift = pass + liftDelay;
    return lerp(1, wordDim, segment(time, lift, lift + .12));
  }

  // MARK: fold

  static double _foldPhase(
    double time,
    (double, double) close,
    (double, double) open,
  ) {
    if (time < close.$1 || time >= open.$2) return 0;
    if (time < close.$2) {
      return foldMaxDeg * easeInOut(segment(time, close.$1, close.$2));
    }
    final s = spring(time - open.$1, foldSpring);
    return foldMaxDeg *
        (1 - s) *
        (1 - segment(time, open.$2 - foldSettle, open.$2));
  }

  static double fold(double time) => time < 6
      ? _foldPhase(time, foldClose, foldOpen)
      : _foldPhase(time, foldReclose, foldReopen);

  static bool panels(double time) =>
      time >= foldClose.$1 && time < foldReopen.$2;
  static bool mapFace(double time) =>
      time >= foldClose.$2 && time < foldReclose.$2;

  /// Panel i under fold angle [deg]: translateY (pt), rotation (deg) and shade (0..1).
  static (double, double, double) panel(
    int i,
    double deg,
    double hp,
    double p,
  ) {
    final th = deg * math.pi / 180;
    final sn = math.sin(th) * foldDir;
    final cs = math.cos(th);
    final near = p / (p - (hp / 2) * sn);
    final far = p / (p + (hp / 2) * sn);
    var c = (hp / 2) * cs * far;
    for (var j = 0; j < i; j++) {
      c += hp * cs * (j.isEven ? near : far);
    }
    final sign = i.isEven ? 1.0 : -1.0;
    final facing = sign * sn;
    final f2 = facing * facing;
    return (
      c - (i + .5) * hp,
      sign * deg,
      facing > 0 ? f2 * foldShadeDown : f2 * foldShadeUp,
    );
  }

  /// y' = cos(th) * y / (1 - k y), x' = x / (1 - k y) about the panel's centre: (cos(th), k).
  static (double, double) panelProjection(int i, double deg, double p) {
    final th = deg * math.pi / 180;
    final k = ((i.isEven ? 1.0 : -1.0) * math.sin(th) * foldDir) / p;
    return (math.cos(th), k);
  }

  // MARK: chips to pins

  static double hover(double time, double pass) =>
      spring(time - pass - liftDelay, hoverSpring);

  static double chipPill(double time, double pass) {
    final lift = pass + liftDelay;
    return segment(time, lift, lift + hoverPill);
  }

  static double _flyStart(int index) => flyStart0 + index * flyStagger;

  static double flight(double time, int index) =>
      spring(time - _flyStart(index), flySpring);

  /// Time chip i first touches the map.
  static double impactAt(int index) =>
      _flyStart(index) + flyDropAfter + dropFall;

  /// Drop of chip i: height (1 = dropHeight above the map, 0 on it) and the squash impulse.
  static (double, double) dropAt(double time, int index) {
    final tau = time - _flyStart(index) - flyDropAfter;
    if (tau <= 0) return (1, 0);
    const fall = dropFall;
    var h = 0.0, at = fall, imp = 0.0;
    if (tau < fall) {
      h = 1 - (tau / fall) * (tau / fall);
    } else {
      imp += math.exp(-(tau - fall) / dropSquashDecay);
    }
    for (final peak in dropBounces) {
      final duration = 2 * fall * math.sqrt(peak);
      if (tau >= at && tau < at + duration) {
        final u = (tau - at) / duration;
        h = 4 * peak * u * (1 - u);
      }
      at += duration;
      if (tau >= at) {
        imp += math.sqrt(peak) * math.exp(-(tau - at) / dropSquashDecay);
      }
    }
    return (h, imp);
  }

  static double pop(double time, int index) {
    final start = popStart + index * popStagger;
    return easeOut(segment(time, start, start + popDur));
  }

  static double dot(double time, int index) {
    if (time >= popStart) return 1 - pop(time, index);
    final start = impactAt(index);
    return easeOut(segment(time, start, start + dotIn));
  }

  static double contact(double time, int index) {
    final start = _flyStart(index) + flyDropAfter;
    if (time < start) return 0;
    final h = dropAt(time, index).$1;
    final landed = segment(time, impactAt(index) + .3, impactAt(index) + .6);
    final value = lerp(shadowAir, shadowGround, 1 - h);
    return lerp(value, shadowRest, landed) * (1 - pop(time, index));
  }

  static double foundCount(double time) {
    if (time >= labelBackAt) return places.toDouble();
    var result = 0.0;
    for (var i = 0; i < places; i++) {
      result += easeOut(segment(time, impactAt(i), impactAt(i) + countRoll));
    }
    return result;
  }

  /// (old label gone 0..1, new label in 0..1); rest (0, 0), found (1, 1).
  static (double, double) labels(double time) {
    (double, double) transition(double start) => (
      easeOut(segment(time, start, start + labelOut)),
      easeOut(
        segment(
          time,
          start + labelOut + labelGap,
          start + labelOut + labelGap + labelIn,
        ),
      ),
    );
    if (time >= labelBackAt) {
      final v = transition(labelBackAt);
      return (1 - v.$2, 1 - v.$1);
    }
    return transition(impactAt(0));
  }

  static double route(double time) {
    if (time < routeRetract.$1) {
      return easeInOut(segment(time, routeDraw.$1, routeDraw.$2));
    }
    return 1 - easeInOut(segment(time, routeRetract.$1, routeRetract.$2));
  }

  static bool onFlatMap(double time) =>
      panels(time) && mapFace(time) && fold(time).abs() < 3;

  static bool inQuiet(double time) =>
      quiet.any((q) => time >= q.$1 && time <= q.$2);
}

enum PpiControl { paste, start, close }

enum _Mode { automatic, stationary, playing }

/// `PastePlacesImportPlayback.swift`: which loop time is on screen at clock time `now`, given autoplay,
/// touches and the three controls. `now` is the block's own clock (seconds).
class PpiPlayback {
  _Mode _mode = _Mode.stationary;
  double _from = 0, _startedAt = 0, _stopAt = PpiMotion.filledAt, _speed = 1;
  bool _thenReset = false, _manualSuccess = false;
  double _resumeAt = double.infinity;
  double? _heldAt;
  int _sequence = 0;
  bool autoPlay = false;

  bool get isHeld => _heldAt != null;

  void start({required bool autoPlay, required double now, double phase = 0}) {
    _mode = autoPlay ? _Mode.automatic : _Mode.stationary;
    _from = PpiMotion.normalized(phase);
    _startedAt = now;
    _stopAt = PpiMotion.filledAt;
    _speed = 1;
    _thenReset = false;
    _manualSuccess = false;
    _resumeAt = double.infinity;
    _heldAt = null;
    _sequence = 0;
    this.autoPlay = autoPlay;
  }

  void setAutoPlay(bool enabled, double now) {
    final current = phase(now);
    autoPlay = enabled;
    _from = current;
    _startedAt = _effective(now);
    _resumeAt = _effective(now) + PpiMotion.resumeAfter;
    if (_mode == _Mode.automatic || _mode == _Mode.stationary) {
      _mode = _Mode.stationary;
    }
  }

  void beginTouch(double now) {
    if (_heldAt != null) return;
    final current = phase(now);
    if (_isAutomatic(now)) {
      _from = current;
      _startedAt = now;
      _mode = _Mode.stationary;
    }
    _heldAt = now;
  }

  void endTouchWithoutAction(double now) {
    final held = _heldAt;
    if (held == null) return;
    if (_mode == _Mode.playing) _startedAt += math.max(0, now - held);
    _heldAt = null;
    _resumeAt = now + PpiMotion.resumeAfter;
  }

  void activate(PpiControl control, double now, {bool hasDraft = false}) {
    final current = phase(now);
    _heldAt = null;
    _from = current;
    _startedAt = now;
    _resumeAt = now + PpiMotion.resumeAfter;
    _speed = 1;
    _thenReset = false;
    _manualSuccess = false;
    _sequence++;
    if (!isEnabled(control, current, hasDraft: hasDraft)) {
      _mode = _Mode.stationary;
      return;
    }
    switch (control) {
      case PpiControl.paste:
        _from = PpiMotion.pasteAt;
        _stopAt = PpiMotion.filledAt;
      case PpiControl.start:
        final own = hasDraft && atRest(current);
        _from = own ? PpiMotion.startAt : math.max(current, PpiMotion.startAt);
        _stopAt = PpiMotion.foundAtTime;
        _manualSuccess = true;
      case PpiControl.close:
        if (current < PpiMotion.startAt) {
          _stopAt = PpiMotion.pasteAt;
          _speed = -1.6;
        } else if (current < PpiMotion.foundAtTime) {
          _stopAt = PpiMotion.foundAtTime;
          _speed = 2.5;
          _thenReset = true;
        } else {
          _from = math.max(current, PpiMotion.resetAt);
          _stopAt = PpiMotion.loop;
        }
    }
    _mode = _Mode.playing;
  }

  /// At rest: nothing of the sample flow on screen (the text area is the user's).
  static bool atRest(double time) =>
      time < PpiMotion.pastePress.down || time >= PpiMotion.restAgain;

  bool isEnabled(PpiControl control, double time, {bool hasDraft = false}) =>
      switch (control) {
        PpiControl.paste => atRest(time),
        PpiControl.start =>
          (time >= PpiMotion.filledAt - .3 && time < PpiMotion.startAt) ||
              (hasDraft && atRest(time)),
        PpiControl.close =>
          time >= PpiMotion.pasteAt && time < PpiMotion.restAgain,
      };

  double phase(double now) {
    final time = _effective(now);
    final elapsed = math.max(0.0, time - _startedAt);
    switch (_mode) {
      case _Mode.automatic:
        return PpiMotion.normalized(_from + elapsed);
      case _Mode.stationary:
        if (autoPlay && time >= _resumeAt) {
          return PpiMotion.normalized(_from + time - _resumeAt);
        }
        return _from;
      case _Mode.playing:
        return _playingPhase(elapsed, time);
    }
  }

  /// Whether the picture can change from this clock time on (the ticker may stop otherwise).
  bool shouldTick(double now) {
    if (_heldAt != null) return false;
    if (_mode == _Mode.playing &&
        _effective(now) - _startedAt < _playingDuration) {
      return true;
    }
    return autoPlay;
  }

  /// The sequence number of a manual import whose last pin has landed (for the success haptic).
  int? successToken(double now) {
    if (_mode != _Mode.playing || !_manualSuccess) return null;
    final current = phase(now);
    return current >= PpiMotion.lastLand && current < PpiMotion.foundAtTime
        ? _sequence
        : null;
  }

  double scriptedPress(PpiControl control, double now) {
    if (!_isAutomatic(now)) return 0;
    return scriptedPressAt(control, phase(now));
  }

  static double scriptedPressAt(PpiControl control, double time) =>
      switch (control) {
        PpiControl.paste => PpiMotion.press(time, PpiMotion.pastePress),
        PpiControl.start => PpiMotion.press(time, PpiMotion.startPress),
        PpiControl.close => PpiMotion.press(time, PpiMotion.closePress),
      };

  double get _playingDuration {
    if (_thenReset) {
      return math.max(0, _stopAt - _from) / math.max(.001, _speed) +
          PpiMotion.loop -
          PpiMotion.resetAt;
    }
    return (_stopAt - _from).abs() / math.max(.001, _speed.abs());
  }

  double _playingPhase(double elapsed, double time) {
    if (_thenReset) {
      final first = math.max(0, _stopAt - _from) / math.max(.001, _speed);
      if (elapsed < first) return _from + elapsed * _speed;
      final reset = PpiMotion.resetAt + elapsed - first;
      if (reset < PpiMotion.loop) return reset;
      return _afterTransition(0, _playingDuration, time);
    }
    final duration = _playingDuration;
    if (elapsed < duration) return _from + elapsed * _speed;
    final endpoint = _speed < 0 || _stopAt >= PpiMotion.loop ? 0.0 : _stopAt;
    return _afterTransition(endpoint, duration, time);
  }

  double _afterTransition(double endpoint, double duration, double time) {
    final nextStart = math.max(_resumeAt, _startedAt + duration);
    return autoPlay && time >= nextStart
        ? PpiMotion.normalized(endpoint + time - nextStart)
        : endpoint;
  }

  bool _isAutomatic(double now) {
    final time = _effective(now);
    return switch (_mode) {
      _Mode.automatic => true,
      _Mode.stationary => autoPlay && time >= _resumeAt,
      _Mode.playing =>
        autoPlay && time >= math.max(_resumeAt, _startedAt + _playingDuration),
    };
  }

  double _effective(double now) => math.min(now, _heldAt ?? now);
}
