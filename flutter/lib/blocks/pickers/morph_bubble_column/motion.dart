import 'dart:math' as math;

import 'package:flutter/animation.dart' show Cubic;

/// Swift's `MorphBubbleColumnMetrics`: colours, layout shares, springs and the 18 s film.
abstract final class MorphBubbleColumnMetrics {
  static const int page = 0x1d1d1b;
  static const int card = 0xf4f4f0;
  static const int gridDot = 0xc9c9c2;
  static const int ink = 0x141414;
  static const int muted = 0x8b8b84;
  static const int onPage = 0xecece6;
  static const double gridStep = 22;

  static const double cardInset = 0;
  static const double cardRadius = 0;
  static const double notchAt = .56;
  static const double notchHeight = 128;
  static const double notchDepth = 34;
  static const double notchRadius = 13;

  static const double columnX = .57;
  static const double unit = .21;
  static const double gap = 14;
  static const double zoomMin = .92;
  static const double zoomMax = 1.08;
  static const List<double> nudge = [.08, -.06, .07, -.08, .05];
  static const double bigW = 1.5;
  static const double bigH = 1.42;
  static const double bigR = .4;
  static const double bigN = 3.6;

  static const double focusDrag = 92;
  static const double focusRubber = .3;
  static const double focusThrow = .16;
  static const double handStiffness = 210;
  static final double handDamping = 2 * .82 * math.sqrt(handStiffness);
  static const double calmStiffness = 70;
  static final double calmDamping = 2 * math.sqrt(calmStiffness);

  static const double dot = .1;
  static const double enterDelay = .2;
  static const double enterStagger = .11;
  static const double bloomOmega = 9;
  static const double bloomZeta = .8;

  static const double openStiffness = 95;
  static const double openDamping = 17.5;
  static const double dismissShare = .6;
  static const double dismissSpeed = 650;
  static const double closeBelow = .8;
  static const double rubber = .22;
  static const double sink = .08;

  static const double typeDelay = .7;
  static const double typeStep = .06;
  static const double countDelay = 1.6;
  static const double countTime = 1.6;
  static const double cursorHz = 1.6;
  static const double pixel = 8;
  static const double pixelGap = .24;
  static const double zoomPhoto = .2;

  static const double sliderRest = .5;
  static const double sliderStiffness = 26;
  static const double sliderDamping = 10.2;
  static const double sliderSteps = 8;

  static const double loop = 18;
  static const List<(double, int)> steps = [
    (1.2, 1),
    (2.7, 2),
    (14.2, 1),
    (15.6, 0),
  ];
  static const double openAt = 4.3;
  static const double zoomInAt = 8.6;
  static const double zoomInTo = .82;
  static const double zoomOutAt = 10.8;
  static const double closeAt = 12.4;
  static const int autoSite = 2;
  static const double userHold = 4;
  static const double openHold = 8;

  static const double imageFade = .35;

  static const easeOut = Cubic(.23, 1, .32, 1);

  static double barTop(MorphBubbleColumnStage room) =>
      room.height - math.max(room.bottom + 4, 14) - 56;

  static double trackX0(MorphBubbleColumnStage room) => cardInset + 10 + 112;
  static double trackX1(MorphBubbleColumnStage room) =>
      room.width - cardInset - 10 - 22;
  static double trackY(MorphBubbleColumnStage room) => barTop(room) + 24;
}

/// One survey site down the column (Swift's `MorphBubbleColumnSite`).
class MorphBubbleColumnSite {
  const MorphBubbleColumnSite({
    required this.photo,
    required this.name,
    required this.coords,
    required this.heading,
    required this.value,
    required this.caption,
    required this.tag,
    required this.ringX,
    required this.ringY,
    required this.ink,
    required this.tint,
  });

  /// The bundled photo's asset name (Swift loads the same Unsplash crop at run time).
  final String photo;
  final String name;
  final String coords;
  final List<String> heading;
  final int value;
  final List<String> caption;
  final String tag;
  final double ringX, ringY;
  final int ink;
  final int tint;

  static const samples = [
    MorphBubbleColumnSite(
      photo: 'site0',
      name: 'GLACIER FRONT',
      coords: '64.02°N 16.21°W',
      heading: ['MEASURE', 'ICE FRONT:', '74 M'],
      value: 74,
      caption: ['TRACKING_CALVING_', 'FACE'],
      tag: 'FRONT SKAFT-1',
      ringX: .6,
      ringY: .42,
      ink: 0xffffff,
      tint: 0x9fb9cc,
    ),
    MorphBubbleColumnSite(
      photo: 'site1',
      name: 'RED STRATA',
      coords: '36.86°N 111.37°W',
      heading: ['SAMPLE', 'STRATA', 'LAYER: 07'],
      value: 36,
      caption: ['MAPPING_RIDGE_', 'LINES'],
      tag: 'GRID K-12',
      ringX: .62,
      ringY: .44,
      ink: 0xffffff,
      tint: 0x9a5a3a,
    ),
    MorphBubbleColumnSite(
      photo: 'site2',
      name: 'DUNE FIELD',
      coords: '23.40°N 12.85°E',
      heading: ['CALCULATE', 'AZIMUTH:', '345°'],
      value: 80,
      caption: ['ANALYZING_SURFACE_', 'BIOME'],
      tag: 'TARGET LUNA-2',
      ringX: .51,
      ringY: .4,
      ink: 0xffffff,
      tint: 0x8fa9b8,
    ),
    MorphBubbleColumnSite(
      photo: 'site3',
      name: 'CRATER RIM',
      coords: '0.67°N 23.47°E',
      heading: ['MEASURE', 'CRATER', 'DEPTH: 2.4KM'],
      value: 12,
      caption: ['SCANNING_CRATER_', 'FIELD'],
      tag: 'RIM MARE-09',
      ringX: .58,
      ringY: .46,
      ink: 0xffffff,
      tint: 0x6a6a68,
    ),
    MorphBubbleColumnSite(
      photo: 'site4',
      name: 'ICE VAULT',
      coords: '64.40°N 16.80°W',
      heading: ['TRACE', 'MELT RATE:', '0.8 M/DAY'],
      value: 24,
      caption: ['SOUNDING_ICE_', 'CAVE'],
      tag: 'VAULT SKAFT-3',
      ringX: .5,
      ringY: .5,
      ink: 0xffffff,
      tint: 0x6f9cc0,
    ),
  ];
}

class MorphBubbleColumnStage {
  double width = 0, height = 0, top = 0, bottom = 0;

  bool same(double w, double h, double t, double b) =>
      w == width && h == height && t == top && b == bottom;
}

/// A bubble this frame: its box, corners (share of half its shorter side), corner exponent, bloom scale
/// and how selected it is (0...1). Mutable and reused every frame.
class MorphBubbleColumnBox {
  double x = 0, y = 0, w = 0, h = 0, r = 1, n = 2, scale = 1, big = 0;
}

typedef _M = MorphBubbleColumnMetrics;

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
double mbcMix(double a, double b, double t) => a + (b - a) * t;

/// True when the loop clock went from [before] to [now] across [at], wrapping at the loop.
bool mbcPassed(double before, double now, double at) =>
    (before < at && now >= at) || (now < before && (at > before || at <= now));

/// The size multiplier of a bubble [t] s after it starts to bloom from a dot.
double mbcBloomScale(double t) {
  if (t <= 0) return _M.dot;
  final wd = _M.bloomOmega * math.sqrt(1 - _M.bloomZeta * _M.bloomZeta);
  final decay = math.exp(-_M.bloomZeta * _M.bloomOmega * t);
  return 1 -
      (1 - _M.dot) *
          decay *
          (math.cos(wd * t) +
              (_M.bloomZeta * _M.bloomOmega / wd) * math.sin(wd * t));
}

/// JavaScript's Math.round: halves round up.
double mbcJsRound(double v) => (v + .5).floorToDouble();

/// A whole site index from a selection value, clamped to the column (NaN-safe).
int mbcSite(double v, int count) {
  if (!v.isFinite || count <= 0) return 0;
  return math.min(count - 1.0, math.max(0.0, mbcJsRound(v))).toInt();
}

/// The column's state, stepped once a frame like the RN frame callback (Swift's
/// `MorphBubbleColumnEngine`), and the gestures that move it.
class MorphBubbleColumnEngine {
  MorphBubbleColumnEngine(this.count)
    : boxes = List.generate(count, (_) => MorphBubbleColumnBox());

  final int count;
  final List<MorphBubbleColumnBox> boxes;
  final stage = MorphBubbleColumnStage();

  double focus = 0, focusVelocity = 0, focusTarget = 0, _focusFrom = 0;
  bool _byHand = false;
  int _lastFocusStep = 0;
  double open = 0, openVelocity = 0, openTarget = 0;
  int openSite = -1;
  double _openFrom = 0;
  double shownFor = 0;

  /// What a drag moves: 0 nothing, 1 the open photo, 2 the slider, 3 the selection.
  int dragMode = 0;
  double slider = _M.sliderRest,
      sliderVelocity = 0,
      sliderTarget = _M.sliderRest;
  int _lastStep = (_M.sliderRest * _M.sliderSteps).round();
  double clock = 0;
  bool looping = false;
  double hold = 0;
  double elapsed = 0;
  bool? _configuredAuto;
  bool reducedMotion = false;

  // Touch: a pan starts after 4 pt of travel; a touch lifted within 400 ms that never got there is a tap.
  double? _touchStart;
  bool _panning = false;
  double _startX = 0, _startY = 0;

  void Function(int index, bool user)? onOpened;
  void Function()? onCloseByHand;
  void Function()? onTick;

  /// Whether a finger is on the block.
  bool get touching => _touchStart != null;

  /// Seconds of elapsed time after which nothing of the entrance moves any more.
  static const double settledEntrance = 1.6;

  /// Nothing left to animate on its own (the clock may sleep).
  bool get still {
    if (looping && !reducedMotion) return false;
    if (hold > 0 && looping) return false;
    if (touching || dragMode != 0) return false;
    if (openSite >= 0)
      return false; // the cursor blinks and the caption's dots run
    if (elapsed < settledEntrance) return false;
    return (focus - focusTarget).abs() < 1e-4 &&
        focusVelocity.abs() < 1e-3 &&
        (slider - sliderTarget).abs() < 1e-4 &&
        sliderVelocity.abs() < 1e-3;
  }

  void configure(
    MorphBubbleColumnStage room, {
    required bool autoPlay,
    required bool reduced,
  }) {
    stage
      ..width = room.width
      ..height = room.height
      ..top = room.top
      ..bottom = room.bottom;
    reducedMotion = reduced;
    final auto = autoPlay && !reduced;
    if (_configuredAuto != auto) {
      _configuredAuto = auto;
      looping = auto;
      clock = 0;
      hold = 0;
    }
  }

  void _select(int index) {
    focusTarget = math.min(count - 1, math.max(0, index)).toDouble();
    _byHand = false;
    if (reducedMotion) {
      focus = focusTarget;
      focusVelocity = 0;
    }
  }

  void _openFocused({required bool user}) {
    if (count <= 0) return;
    final index = mbcSite(focusTarget, count);
    openSite = index;
    openTarget = 1;
    shownFor = 0;
    onOpened?.call(index, user);
  }

  void _close(double velocity) {
    openTarget = 0;
    openVelocity = velocity;
  }

  static void _spring(
    List<double> sv,
    double target,
    double dt,
    double k,
    double c,
  ) {
    sv[1] += (k * (target - sv[0]) - c * sv[1]) * dt;
    sv[0] += sv[1] * dt;
  }

  final _sv = [0.0, 0.0];

  /// One frame of [dt] seconds (Swift clamps a frame to 0.064 s; callers walk long gaps in steps).
  void advance(double dt) {
    if (count <= 0 || dt <= 0) return;
    elapsed += dt;
    final isOpen = openSite >= 0;

    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        // The loop takes over again from its resting state: closed, the top site selected.
        clock = 0;
        if (isOpen) _close(0);
        sliderTarget = _M.sliderRest;
        _select(0);
      }
    } else if (looping) {
      final before = clock;
      final t = (before + dt) % _M.loop;
      clock = t;
      for (final step in _M.steps) {
        if (mbcPassed(before, t, step.$1)) _select(step.$2);
      }
      if (mbcPassed(before, t, _M.openAt) && !isOpen && count > _M.autoSite) {
        _select(_M.autoSite);
        _openFocused(user: false);
      }
      if (mbcPassed(before, t, _M.zoomInAt)) sliderTarget = _M.zoomInTo;
      if (mbcPassed(before, t, _M.zoomOutAt)) sliderTarget = _M.sliderRest;
      if (mbcPassed(before, t, _M.closeAt) && isOpen) _close(0);
    }

    if (dragMode != 3) {
      final k = _byHand ? _M.handStiffness : _M.calmStiffness;
      final c = _byHand ? _M.handDamping : _M.calmDamping;
      _sv[0] = focus;
      _sv[1] = focusVelocity;
      _spring(_sv, focusTarget, dt, k, c);
      focus = _sv[0].isFinite ? _sv[0] : focusTarget;
      focusVelocity = _sv[1].isFinite ? _sv[1] : 0;
    }

    if (dragMode != 1) {
      if (reducedMotion) {
        // Without spatial motion the photo only fades in and out.
        final gap = openTarget - open;
        open +=
            (gap > 0 ? 1 : (gap < 0 ? -1 : 0)) * math.min(gap.abs(), dt / .25);
        openVelocity = 0;
      } else {
        _sv[0] = open;
        _sv[1] = openVelocity;
        _spring(_sv, openTarget, dt, _M.openStiffness, _M.openDamping);
        open = _sv[0];
        openVelocity = _sv[1];
      }
      if (openTarget == 0 && open < .002 && openVelocity.abs() < .05) {
        open = 0;
        openVelocity = 0;
        openSite = -1;
      }
    }
    if (openSite >= 0) shownFor += dt;

    if (dragMode != 2) {
      _sv[0] = slider;
      _sv[1] = sliderVelocity;
      _spring(_sv, sliderTarget, dt, _M.sliderStiffness, _M.sliderDamping);
      slider = _sv[0];
      sliderVelocity = _sv[1];
    }
    final stepNow = (slider * _M.sliderSteps).round();
    if (stepNow != _lastStep && dragMode == 2) onTick?.call();
    _lastStep = stepNow;
    final siteNow = mbcSite(focus, count);
    if (siteNow != _lastFocusStep && dragMode == 3) onTick?.call();
    _lastFocusStep = siteNow;

    layoutBoxes();
  }

  /// Where each bubble sits this frame (Swift's `columnBoxes`), written into [boxes].
  void layoutBoxes() {
    final room = stage;
    final cardW = room.width - 2 * _M.cardInset;
    final unit = cardW * _M.unit * mbcMix(_M.zoomMin, _M.zoomMax, slider);
    final still = reducedMotion;
    var total = 0.0;
    for (var s = 0; s < count; s++) {
      final b = boxes[s];
      final big = _clamp01(1 - (s - focus).abs());
      // Corners ease more than size, so a half-selected bubble still reads as round.
      final soft = big * big * (3 - 2 * big);
      final scale = still
          ? 1.0
          : mbcBloomScale(elapsed - _M.enterDelay - s * _M.enterStagger);
      b
        ..w = mbcMix(1, _M.bigW, big) * unit * scale
        ..h = mbcMix(1, _M.bigH, big) * unit * scale
        ..r = mbcMix(1, _M.bigR, soft)
        ..n = mbcMix(2, _M.bigN, soft)
        ..scale = scale
        ..big = big;
      total += mbcMix(1, _M.bigH, big) * unit + (s > 0 ? _M.gap : 0);
    }
    final top = math.max(room.top, 50) + 92;
    final bottom = _M.barTop(room) - 18;
    final fit = math.min(1.0, (bottom - top) / math.max(1.0, total));
    var y = (top + bottom) / 2 - total * fit / 2;
    for (var s = 0; s < count; s++) {
      final b = boxes[s];
      final slotH = mbcMix(1, _M.bigH, b.big) * unit * fit;
      b
        ..w *= fit
        ..h *= fit;
      final cx =
          _M.cardInset +
          cardW * _M.columnX +
          _M.nudge[s % _M.nudge.length] * unit * (1 - b.big);
      b
        ..x = cx - b.w / 2
        ..y = y + (slotH - b.h) / 2;
      y += slotH + _M.gap * fit;
    }
  }

  // MARK: touch

  bool _onSlider(double x, double y) {
    final top = _M.barTop(stage);
    return x > _M.trackX0(stage) - 18 &&
        x < _M.trackX1(stage) + 18 &&
        y > top &&
        y < top + 56;
  }

  void _setSlider(double x) {
    final x0 = _M.trackX0(stage), x1 = _M.trackX1(stage);
    final value = _clamp01((x - x0) / math.max(1, x1 - x0));
    slider = value;
    sliderTarget = value;
    sliderVelocity = 0;
  }

  /// A finger went down at ([x], [y]) at [time] seconds (pointer time stamps).
  void touchDown(double x, double y, double time) {
    _touchStart = time;
    _panning = false;
    _startX = x;
    _startY = y;
  }

  void touchMove(double x, double y) {
    if (_touchStart == null) return;
    final dx = x - _startX, dy = y - _startY;
    if (!_panning) {
      if (dx * dx + dy * dy < 16) return;
      _panning = true;
      _panStart(_startX, _startY);
    }
    _panUpdate(x, dy);
  }

  void touchUp(double x, double y, double time, double velocityY) {
    final start = _touchStart ?? time;
    _touchStart = null;
    if (_panning) {
      _panning = false;
      _panEnd(velocityY);
    } else if (time - start <= .4) {
      _tap(x, y);
    }
  }

  /// The system took the touch away: whatever the drag held is let go.
  void touchCancel() {
    if (_touchStart == null) return;
    _touchStart = null;
    if (!_panning) return;
    _panning = false;
    if (dragMode == 3) {
      focusTarget = mbcSite(focus, count).toDouble();
      _byHand = true;
    }
    dragMode = 0;
  }

  void _panStart(double x, double y) {
    hold = openSite >= 0 ? _M.openHold : _M.userHold;
    if (_onSlider(x, y)) {
      dragMode = 2;
      _setSlider(x);
      return;
    }
    if (openSite >= 0) {
      if (openTarget == 1) {
        dragMode = 1;
        _openFrom = open;
      } else {
        dragMode = 0;
      }
      return;
    }
    dragMode = 3;
    _focusFrom = focus;
    focusVelocity = 0;
  }

  void _panUpdate(double x, double translationY) {
    switch (dragMode) {
      case 2:
        _setSlider(x);
      case 1:
        final distance = math.max(1.0, stage.height * _M.dismissShare);
        final p = _openFrom - translationY / distance;
        open = p > 1 ? 1 + (p - 1) * _M.rubber : math.max(0.0, p);
      case 3:
        final raw = _focusFrom + translationY / _M.focusDrag;
        final top = math.max(0, count - 1).toDouble();
        final over = raw < 0 ? raw : (raw > top ? raw - top : 0.0);
        final give = _M.focusRubber * over / (_M.focusRubber + over.abs());
        focus = raw < 0 ? give : (raw > top ? top + give : raw);
    }
  }

  void _panEnd(double velocityY) {
    final mode = dragMode;
    dragMode = 0;
    if (mode == 1) {
      final distance = math.max(1.0, stage.height * _M.dismissShare);
      final velocity = -velocityY / distance;
      if (velocityY > _M.dismissSpeed ||
          (open < _M.closeBelow && velocityY > -_M.dismissSpeed)) {
        _close(velocity);
        onCloseByHand?.call();
      } else {
        openTarget = 1;
        openVelocity = velocity;
      }
    } else if (mode == 3) {
      final velocity = velocityY.isFinite ? velocityY / _M.focusDrag : 0.0;
      focusTarget = mbcSite(focus + velocity * _M.focusThrow, count).toDouble();
      focusVelocity = reducedMotion ? 0 : velocity;
      _byHand = true;
      if (reducedMotion) focus = focusTarget;
    }
  }

  void _tap(double x, double y) {
    if (_onSlider(x, y)) {
      hold = openSite >= 0 ? _M.openHold : _M.userHold;
      final x0 = _M.trackX0(stage), x1 = _M.trackX1(stage);
      sliderTarget = _clamp01((x - x0) / math.max(1, x1 - x0));
      onTick?.call();
      return;
    }
    if (openSite >= 0) return;
    for (var s = 0; s < count; s++) {
      final b = boxes[s];
      final pad = math.max(0.0, (44 - math.min(b.w, b.h)) / 2);
      if (x > b.x - pad &&
          x < b.x + b.w + pad &&
          y > b.y - pad &&
          y < b.y + b.h + pad) {
        if (s == mbcSite(focusTarget, count) && (focus - s).abs() < .35) {
          hold = _M.openHold;
          _openFocused(user: true);
        } else {
          hold = _M.userHold;
          _select(s);
          onTick?.call();
        }
        return;
      }
    }
  }
}

/// A small dot-matrix alphabet, seven pixels high (Swift's `MorphBubbleColumnGlyphs`).
const Map<String, List<String>> mbcGlyphs = {
  '0': ['01110', '10001', '10011', '10101', '11001', '10001', '01110'],
  '1': ['00100', '01100', '00100', '00100', '00100', '00100', '01110'],
  '2': ['01110', '10001', '00001', '00010', '00100', '01000', '11111'],
  '3': ['11110', '00001', '00001', '01110', '00001', '00001', '11110'],
  '4': ['00010', '00110', '01010', '10010', '11111', '00010', '00010'],
  '5': ['11111', '10000', '11110', '00001', '00001', '10001', '01110'],
  '6': ['00110', '01000', '10000', '11110', '10001', '10001', '01110'],
  '7': ['11111', '00001', '00010', '00100', '01000', '01000', '01000'],
  '8': ['01110', '10001', '10001', '01110', '10001', '10001', '01110'],
  '9': ['01110', '10001', '10001', '01111', '00001', '00010', '01100'],
  '+': ['00000', '00100', '00100', '11111', '00100', '00100', '00000'],
  '-': ['00000', '00000', '00000', '11111', '00000', '00000', '00000'],
  ':': ['0', '1', '1', '0', '1', '1', '0'],
  'P': ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
  'M': ['10001', '11011', '10101', '10101', '10001', '10001', '10001'],
  ' ': ['000', '000', '000', '000', '000', '000', '000'],
};
