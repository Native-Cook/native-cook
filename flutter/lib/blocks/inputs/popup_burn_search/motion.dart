import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// Timeline, geometry and touch logic of Popup Burn Search (Swift's `PopupBurnSearchModel`): pure
/// functions of time, so the three stacks match.
abstract final class PopupBurnSearchMotion {
  static const double loop = 9;
  static const double never = 1e9;

  static const query = 'WHAT SHOULD I COOK TONIGHT?';
  static const answers = [
    ['order', 'noodles'],
    ['just toast'],
    ['cereal', 'again'],
    ['call mom'],
    ['eggs,', 'somehow'],
    ['raid the', 'fridge'],
  ];

  /// Window centres from (cx, pileY).
  static const offsets = [
    Offset(-62, -140),
    Offset(64, -88),
    Offset(-70, -22),
    Offset(70, 32),
    Offset(-62, 96),
    Offset(58, 150),
  ];
  static const statuses = [
    'TYPE A QUESTION, THEN SEARCH',
    '6 ANSWERS FOUND',
    '1 ANSWER LEFT',
    '2 ANSWERS LEFT',
    '3 ANSWERS LEFT',
    '4 ANSWERS LEFT',
    '5 ANSWERS LEFT',
    'NOTHING LEFT. ASK AGAIN?',
  ];

  static const double winW = 214, winH = 118, titleH = 18, burnLength = 1.8;

  // Base story (loop time).
  static const double typeStart = .9,
      burstAt = 2.5,
      pressAt = 3.05,
      spawnAt = 3.25,
      spawnGap = .16,
      burnAt = 4.9,
      burnGap = .18,
      selectAt = 7.65,
      burstOff = 7.7;

  // MARK: layout

  static double barY(double h) => h * .29;
  static double buttonX(double w) => w / 2 + 122;
  static double pileY(double h) => barY(h) + 260;

  static Rect windowRect(int i, double w, double h) => Rect.fromCenter(
    center: Offset(w / 2 + offsets[i].dx, pileY(h) + offsets[i].dy),
    width: winW,
    height: winH,
  );

  static bool buttonHit(Offset p, double w, double h) =>
      (p.dx - buttonX(w)).abs() < 44 && (p.dy - barY(h)).abs() < 36;

  // MARK: math

  static double hash(double x) {
    final v = math.sin(x) * 43758.5453;
    return v - v.floorToDouble();
  }

  static double h3(int a, int b, double c) =>
      hash(a * 12.7 + b * 57.3 + c * 3.71 + .5);

  static double seg(double t, double a, double b) =>
      math.min(math.max((t - a) / (b - a), 0.0), 1.0);
  static double lerp(double a, double b, double t) => a + (b - a) * t;
  static double easeOutCubic(double x) => 1 - math.pow(1 - x, 3).toDouble();
  static double easeInCubic(double x) => x * x * x;
  static double easeInOutCubic(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeInOutSine(double x) => -(math.cos(math.pi * x) - 1) / 2;
  static double easeOutBack(double x) {
    const c1 = 1.2, c3 = c1 + 1;
    return 1 + c3 * math.pow(x - 1, 3) + c1 * math.pow(x - 1, 2);
  }

  static double easeInBack(double x) {
    const c1 = 1.70158, c3 = c1 + 1;
    return c3 * x * x * x - c1 * x * x;
  }

  /// A damped spring from 0 to 1 (response, damping ratio), as SwiftUI's `.spring`.
  static double spring(double t, double response, double damping) {
    if (t <= 0) return 0;
    final w0 = 2 * math.pi / response;
    final wd = w0 * math.sqrt(1 - damping * damping);
    return 1 -
        math.exp(-damping * w0 * t) *
            (math.cos(wd * t) + damping * w0 / wd * math.sin(wd * t));
  }

  /// Loop time at which character i of the query appears.
  static double charTime(int i) => .9 + .056 * i + (hash(i + 1.0) - .5) * .03;

  // MARK: burn geometry (age a since a window ignites)

  static double burnFront(double a, Rect rect) {
    final u = easeInOutSine(seg(a, .15, 1.6));
    return rect.bottom + 4 - u * (winH + 26);
  }

  static double flameGrow(double a) =>
      easeOutBack(seg(a, 0, .28)) * flameDie(a);

  /// 1 while the fire has paper to eat, 0 once the window is gone.
  static double flameDie(double a) => 1 - easeInCubic(seg(a, 1.25, 1.8));

  /// The jagged burn edge, 24 points (x, y pairs into [out]) from left − 2 to right + 14, clamped
  /// to the window's top.
  static void edgePoints(int i, double a, Rect rect, Float64List out) {
    final front = burnFront(a, rect);
    final q = (a * 12).floorToDouble();
    for (var k = 0; k < 24; k++) {
      final x = rect.left - 2 + k * 10;
      final j =
          (hash(k * 3.1 + i * 17.9) - .5) * 12 + 4 * math.sin(k * 1.7 + q * .5);
      out[k * 2] = x;
      out[k * 2 + 1] = math.max(front + j, rect.top - 2);
    }
  }

  static const flameHeight = [1.0, 1.0, .7, .45];
  static const flameWidth = [1.0, 1.0, .8, .6];
  static const flameDepth = [26.0, 26.0, 18.0, 10.0];

  /// One layer (0 shadow, 1 red, 2 orange, 3 yellow) of a window's flame crown as a closed polygon
  /// into [path]: six tongues fanning out from the middle, re-drawn 12 times a second, over a bowl
  /// that hangs below the front.
  static void flameContour(
    int i,
    int l,
    double a,
    Rect rect,
    Path path, {
    double dx = 0,
    double dy = 0,
  }) {
    final g = flameGrow(a);
    final front = burnFront(a, rect);
    final left = rect.left - 8, right = rect.right + 8;
    final mid = (left + right) / 2;
    const n = 6;
    final step = (right - left) / n;
    final q = (a * 12).floorToDouble();
    final ws = flameWidth[l] * (.3 + .7 * flameDie(a)), hs = flameHeight[l];
    double px(double x) => mid + (x - mid) * ws + dx;
    final valley = 10 * g * hs;
    path
      ..reset()
      ..moveTo(px(left), front + 2 + dy)
      ..lineTo(px(left), front - valley + dy);
    for (var j = 0; j < n; j++) {
      final base = left + (j + .5) * step;
      final tall = 70 + 50 * h3(j, i, 1);
      final alt = j % 2 == 1 ? .55 : (j == 0 || j == n - 1 ? .8 : 1.0);
      final flick = .85 + .25 * h3(j, i, q + 50);
      final hgt = tall * alt * flick * g * hs;
      final tipX = base + (base - mid) * .45 + (h3(j, i, q + 90) - .5) * 16;
      path
        ..lineTo(px(tipX), front - hgt + dy)
        ..lineTo(px(left + (j + 1) * step), front - valley + dy);
    }
    path.lineTo(px(right), front + 2 + dy);
    final depth = flameDepth[l] * g;
    for (var k = 1; k < 8; k++) {
      final f = k / 8;
      path.lineTo(
        px(right - (right - left) * f),
        front + 2 + depth * 4 * f * (1 - f) + dy,
      );
    }
    path.close();
  }

  /// Fields per particle in [embers]' output: x, y, size, angle, colour, alpha.
  static const particleStride = 6;

  /// Up to 17 rising embers and ash flakes into [out]; returns how many.
  static int embers(int i, double a, Rect rect, Float64List out) {
    var n = 0;
    void put(
      double x,
      double y,
      double size,
      double angle,
      int color,
      double alpha,
    ) {
      final o = n * particleStride;
      out[o] = x;
      out[o + 1] = y;
      out[o + 2] = size;
      out[o + 3] = angle;
      out[o + 4] = color.toDouble();
      out[o + 5] = alpha;
      n++;
    }

    for (var k = 0; k < 12; k++) {
      final b = .3 + .09 * k;
      final life = .8 + .3 * h3(k, i, 3);
      final s = (a - b) / life;
      if (s < 0 || s >= 1) continue;
      final x0 = rect.left + (.08 + .84 * h3(k, i, 4)) * winW;
      final y0 = burnFront(b, rect);
      final x = x0 + 12 * math.sin(2 * math.pi * (s * 1.2 + h3(k, i, 6)));
      final y = y0 - s * (70 + 70 * h3(k, i, 5));
      final color = s < .35 ? 0xFFE03D : (s < .7 ? 0xFF8C1A : 0xE8203A);
      final alpha = s < .6 ? 1.0 : 1 - (s - .6) / .4;
      put(x, y, 6 - 4 * s, 0, color, alpha);
    }
    for (var k = 0; k < 5; k++) {
      final b = .5 + .2 * k;
      final s = (a - b) / 1.1;
      if (s < 0 || s >= 1) continue;
      final x0 = rect.left + (.1 + .8 * h3(k, i, 7)) * winW;
      final y0 = burnFront(b, rect);
      final x = x0 + (h3(k, i, 8) - .5) * 32 * math.sin(math.pi * s);
      final y = y0 - s * (50 + 40 * h3(k, i, 9));
      put(x, y, 4 + 2 * h3(k, i, 10), 3 * s, 0x1C120C, .85 * (1 - s));
    }
    return n;
  }

  /// Starburst polygon around (0, 0) into [path], 13 spikes; q is the 8 fps boil frame.
  static void burstPath(double q, Path path) {
    path.reset();
    const n = 13;
    for (var j = 0; j < n; j++) {
      final base = j / n * 2 * math.pi - math.pi / 2;
      final boil = 1 + (hash(j * 7.7 + q * 1.3) - .5) * .1;
      final outer = (52 + 30 * hash(j * 4.3 + 11)) * boil;
      final inner = 27 + 6 * hash(j * 2.9 + 23);
      final ao = base + (hash(j * 5.9 + 31) - .5) * .24;
      final ai = base + math.pi / n;
      if (j == 0) {
        path.moveTo(outer * math.cos(ao), outer * math.sin(ao));
      } else {
        path.lineTo(outer * math.cos(ao), outer * math.sin(ao));
      }
      path.lineTo(inner * math.cos(ai), inner * math.sin(ai));
    }
    path.close();
  }
}

typedef _M = PopupBurnSearchMotion;

/// What happens when, in one time frame (loop time while playing, takeover time after a touch).
class PopupBurnSearchStory {
  double typeStart = _M.never,
      selectAt = _M.never,
      burstAt = _M.never,
      burstOff = _M.never,
      pressAt = -_M.never,
      cursorUntil = _M.never;
  final spawn = List<double>.filled(6, _M.never);
  final burn = List<double>.filled(6, _M.never);

  static PopupBurnSearchStory base() {
    final s = PopupBurnSearchStory()
      ..typeStart = _M.typeStart
      ..selectAt = _M.selectAt
      ..burstAt = _M.burstAt
      ..burstOff = _M.burstOff
      ..pressAt = _M.pressAt;
    for (var i = 0; i < 6; i++) {
      s.spawn[i] = _M.spawnAt + _M.spawnGap * i;
      s.burn[i] = _M.burnAt + _M.burnGap * (5 - i);
    }
    return s;
  }

  /// The base story with every event after t dropped (a touch took over at loop time t).
  static PopupBurnSearchStory cut(double t) {
    final s = base();
    if (s.typeStart > t) s.typeStart = _M.never;
    if (s.selectAt > t) s.selectAt = _M.never;
    if (s.burstAt > t) s.burstAt = _M.never;
    if (s.burstOff > t) s.burstOff = _M.never;
    if (s.pressAt > t) {
      s.pressAt = -_M.never;
      for (var i = 0; i < 6; i++) {
        s.spawn[i] = _M.never;
      }
    }
    for (var i = 0; i < 6; i++) {
      if (s.burn[i] > t) s.burn[i] = _M.never;
    }
    s.cursorUntil = t;
    return s;
  }

  static PopupBurnSearchStory shown(double t) {
    final s = PopupBurnSearchStory()
      ..typeStart = t - 10
      ..burstAt = t - 10
      ..cursorUntil = -_M.never;
    for (var i = 0; i < 6; i++) {
      s.spawn[i] = t - 10;
    }
    return s;
  }

  int typed(double t) {
    if (t >= selectAt + .25) return 0;
    var n = 0;
    for (var i = 0; i < _M.query.length; i++) {
      if (t >= typeStart + _M.charTime(i) - _M.typeStart) n++;
    }
    return n;
  }

  bool standing(int i) => spawn[i] < _M.never && burn[i] >= _M.never;
  bool gone(int i, double t) =>
      spawn[i] >= _M.never ||
      (burn[i] < _M.never && t >= burn[i] + _M.burnLength);
}

/// One frame of the block, written in place by [make].
class PopupBurnSearchFrame {
  double t = 0;
  int typed = 0;
  bool selected = false, caret = true, reduced = false;
  double burstScale = 0, burstAngle = 0, burstQ = 0, press = 0;
  double cursorX = 0, cursorY = 0, cursorAlpha = 0, cursorSquish = 1;
  int status = 0;
  final spawnAge = List<double>.filled(6, -1);
  final burnAge = List<double>.filled(6, -1);

  void make(PopupBurnSearchStory s, double t, bool reduced) {
    this.t = t;
    this.reduced = reduced;
    typed = s.typed(t);
    selected = t >= s.selectAt && t < s.selectAt + .25;
    final typing = typed > 0 && typed < _M.query.length;
    caret = !selected && (reduced || typing || (t / .5).floor() % 2 == 0);

    // Starburst: spring pop, a pulse on the click, shrink on the way out.
    burstScale = 0;
    burstAngle = 0;
    if (t >= s.burstAt) {
      final a = t - s.burstAt;
      final sp = reduced ? 1.0 : _M.spring(a, .5, .55);
      var scale = sp;
      final p = t - s.pressAt;
      if (p >= 0 && p < .3 && !reduced) {
        scale *= 1 + .12 * math.sin(math.pi * p / .3);
      }
      scale *= 1 - _M.easeInBack(_M.seg(t, s.burstOff, s.burstOff + .25));
      burstScale = math.max(0, scale);
      burstAngle = reduced ? 0 : -25 * (1 - sp);
    }
    burstQ = reduced ? 0 : (t * 8).floorToDouble();

    final p = t - s.pressAt;
    press = 0;
    if (p >= 0 && p < .2) {
      press = p < .06
          ? _M.easeOutCubic(p / .06)
          : 1 - _M.easeOutCubic((p - .06) / .14);
    }

    // Cursor: the loop's own path, frozen and faded when a touch takes over.
    cursorX = cursorY = cursorAlpha = 0;
    cursorSquish = 1;
    if (!reduced) {
      final c = math.min(t, s.cursorUntil);
      final m = _M.easeInOutCubic(_M.seg(c, 2.3, 2.95));
      var x = _M.lerp(-82, 2, m) + 30 * math.sin(math.pi * m);
      var y = _M.lerp(190, 6, m);
      final d = _M.easeInOutCubic(_M.seg(c, 3.6, 4.2));
      x = _M.lerp(x, 34, d);
      y = _M.lerp(y, 74, d);
      cursorX = x;
      cursorY = y;
      cursorAlpha =
          _M.seg(c, 2.3, 2.45) *
          (1 - _M.seg(c, 3.9, 4.2)) *
          (1 - _M.seg(t, s.cursorUntil, s.cursorUntil + .2));
      final q = c - _M.pressAt;
      if (q >= 0 && q < .06) {
        cursorSquish = 1 - .2 * q / .06;
      } else if (q >= .06 && q < .2) {
        cursorSquish = .8 + .2 * _M.easeOutCubic((q - .06) / .14);
      }
    }

    var anySpawned = false;
    var left = 0;
    for (var i = 0; i < 6; i++) {
      spawnAge[i] = -1;
      burnAge[i] = -1;
      if (t >= s.spawn[i]) {
        spawnAge[i] = t - s.spawn[i];
        anySpawned = true;
      }
      if (t >= s.burn[i]) burnAge[i] = t - s.burn[i];
      if (s.spawn[i] < _M.never && burnAge[i] < 1.0) left++;
    }
    if (!anySpawned || t >= s.selectAt + .25) {
      status = 0;
    } else if (left == 0) {
      status = 7;
    } else if (left == 6) {
      status = 1;
    } else {
      status = left + 1;
    }
  }
}

/// Plays the loop, takes over on touch, and eases back to the loop 2 s after the last touch
/// (Swift's `PopupBurnSearchDriver`).
class PopupBurnSearchDriver {
  bool manual = false;
  double? _loopStart;
  double _epoch = 0;
  PopupBurnSearchStory story = PopupBurnSearchStory();
  final _base = PopupBurnSearchStory.base();
  double _lastTouch = -_M.never;
  bool _returning = false;
  double? _settleAt;
  bool _reducedReady = false;

  void reset() {
    manual = false;
    _loopStart = null;
    story = PopupBurnSearchStory();
    _returning = false;
    _settleAt = null;
    _reducedReady = false;
  }

  void frame(
    PopupBurnSearchFrame out,
    double now, {
    required bool auto,
    required bool reduced,
  }) {
    if (reduced) {
      if (!_reducedReady) {
        _reducedReady = true;
        manual = true;
        _epoch = now;
        story = PopupBurnSearchStory.shown(0);
      }
      out.make(story, now - _epoch, true);
      return;
    }
    if (!manual) {
      if (auto) {
        final start = _loopStart ??= now;
        out.make(_base, (now - start) % _M.loop, false);
        return;
      }
      out.make(story, now - _epoch, false);
      return;
    }
    _settle(now, now - _epoch, auto);
    out.make(story, now - _epoch, false);
  }

  void _settle(double now, double t, bool auto) {
    if (now - _lastTouch < 2) return;
    if (!_returning) {
      _returning = true;
      _igniteAll(t, _M.burnGap);
    }
    for (var i = 0; i < 6; i++) {
      if (!story.gone(i, t)) return;
    }
    if (_settleAt == null) {
      var end = t;
      if (story.typed(t) > 0 && story.selectAt >= _M.never) {
        story.selectAt = t + .1;
      }
      if (story.selectAt < _M.never) end = math.max(end, story.selectAt + .25);
      if (t >= story.burstAt && story.burstOff >= _M.never) {
        story.burstOff = t + .15;
      }
      if (story.burstAt < _M.never && story.burstOff < _M.never) {
        end = math.max(end, story.burstOff + .25);
      }
      _settleAt = end + .3;
    }
    if (t >= _settleAt!) {
      manual = false;
      _returning = false;
      _settleAt = null;
      story = PopupBurnSearchStory();
      if (auto) {
        _loopStart = now;
      } else {
        _epoch = now;
      }
    }
  }

  void _igniteAll(double t, double gap) {
    var rank = 0;
    for (var i = 5; i >= 0; i--) {
      if (!story.standing(i)) continue;
      story.burn[i] = math.max(t + rank * gap, story.spawn[i] + .3);
      rank++;
    }
  }

  /// A finger went down: the story becomes ours from here.
  void takeOver(double now, {required bool auto}) {
    if (!manual) {
      final start = _loopStart;
      if (auto && start != null) {
        final tau = (now - start) % _M.loop;
        _epoch = now - tau;
        story = PopupBurnSearchStory.cut(tau);
      } else {
        _epoch = now;
        story = PopupBurnSearchStory();
      }
      manual = true;
    }
    _lastTouch = now;
    _returning = false;
    _settleAt = null;
  }

  /// Tap on the search button.
  bool search(double now) {
    final t = now - _epoch;
    story.pressAt = t;
    if (story.typed(t) < _M.query.length || story.selectAt < _M.never) {
      story
        ..typeStart = t - 2
        ..selectAt = _M.never;
    }
    if (!(t >= story.burstAt && t < story.burstOff)) {
      story
        ..burstAt = t
        ..burstOff = _M.never;
    }
    var k = 0;
    for (var i = 0; i < 6; i++) {
      if (!story.gone(i, t)) continue;
      story.spawn[i] = t + .2 + _M.spawnGap * k;
      story.burn[i] = _M.never;
      k++;
    }
    return true;
  }

  /// Tap on a window: the topmost standing one under the finger ignites.
  bool burn(Offset p, double now, double w, double h) {
    final t = now - _epoch;
    for (var i = 5; i >= 0; i--) {
      if (!story.standing(i) || t < story.spawn[i]) continue;
      if (_M.windowRect(i, w, h).contains(p)) {
        story.burn[i] = t;
        return true;
      }
    }
    return false;
  }

  /// Long press: everything standing ignites, bottom first.
  bool burnAll(double now) {
    final t = now - _epoch;
    var any = false;
    for (var i = 0; i < 6; i++) {
      if (story.standing(i)) any = true;
    }
    _igniteAll(t, .12);
    return any;
  }
}
