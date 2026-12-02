import 'dart:math' as math;

import 'art.dart';
import 'motion.dart';

typedef _M = CrossStitchInputMotion;

/// The name being typed by the user (Swift's `CrossStitchInputUserName`).
class StitchUserName {
  StitchUserName({
    required this.layout,
    required this.typedAt,
    required this.fromX,
    required this.fromY,
    required this.movedAt,
    required this.thread,
    required this.threadFrom,
    required this.threadAt,
  }) : present = List.filled(layout.count.length, 0.0),
       sx = List.filled(layout.count.length, 0.0),
       sy = List.filled(layout.count.length, 0.0);

  CrossStitchLayout layout;
  List<double> typedAt, fromX, fromY;
  double movedAt;
  int thread;
  StitchRGB threadFrom;
  double threadAt;

  /// Per glyph, filled by [update]: stitches worked, and the glide offsets (cells).
  List<double> present, sx, sy;

  static const glide = .35;
  static double stitchDuration(int count) => .15 + .055 * count;

  /// Brings [present], [sx] and [sy] to [now].
  void update(double now, {bool whole = false}) {
    final n = layout.count.length;
    if (present.length != n) {
      present = List.filled(n, 0.0);
      sx = List.filled(n, 0.0);
      sy = List.filled(n, 0.0);
    }
    final k = 1 - _M.easeInOut(_M.seg(now, movedAt, movedAt + glide));
    for (var i = 0; i < n; i++) {
      final c = layout.count[i].toDouble();
      present[i] = whole
          ? c
          : c *
                math.min(
                  1,
                  math.max(
                    0,
                    (now - typedAt[i]) / stitchDuration(layout.count[i]),
                  ),
                );
      sx[i] = fromX[i] * k;
      sy[i] = fromY[i] * k;
    }
  }

  StitchRGB colour(double now) => StitchArt.mix(
    threadFrom,
    StitchArt.threads[thread].$2,
    _M.easeInOut(_M.seg(now, threadAt, threadAt + .3)),
  );

  double worked() {
    var s = 0.0;
    for (final p in present) {
      s += p;
    }
    return s;
  }

  bool get stitching {
    for (var i = 0; i < layout.count.length; i++) {
      if (present[i] < layout.count[i]) return true;
    }
    return false;
  }

  /// The needle while the user types: (x, y, fromX, fromY, busy). It follows the newest letter that
  /// is still being worked; otherwise it rests. Needs [update] first.
  (double, double, double, double, double) needleTarget(StitchGeo g) {
    final l = layout;
    final h = g.cell * .4;
    for (var i = l.count.length - 1; i >= 0; i--) {
      if (l.count[i] <= 0 || present[i] >= l.count[i]) continue;
      final k = math.min(l.count[i] - 1, present[i].floor());
      final s = l.first[i] + k;
      final x = g.cx + (l.cx[s] + sx[i]) * g.cell,
          y = g.cy + (l.cy[s] + sy[i]) * g.cell;
      final p = StitchArt.needlePoint(x, y, h, present[i] - k);
      return (p.$1, p.$2, x - h, y + h, 1);
    }
    if (l.total == 0) return (g.parkX, g.parkY, g.parkX - 30, g.parkY + 6, 0);
    final last = l.total - 1, gi = l.glyphOf[last];
    return (
      g.parkX,
      g.parkY,
      g.cx + (l.cx[last] + sx[gi]) * g.cell - h,
      g.cy + (l.cy[last] + sy[gi]) * g.cell - h,
      0,
    );
  }
}

enum StitchMode { auto, user, back, still }

/// The loop clock, the user's name and the needle (Swift's `CrossStitchInputEngine`).
class StitchEngine {
  StitchEngine() {
    user = _userFor(
      restL,
      List.filled(restL.count.length, -100.0),
      _M.restThread,
    );
  }

  static const returnFor = .8;

  final restL = CrossStitchFont.layout(_M.restText);
  final secondL = CrossStitchFont.layout(_M.secondText);
  final borderCount = CrossStitchFont.border().$1.length.toDouble();

  StitchGeo? geo;
  bool autoEnabled = false, reduced = false, focused = false;
  double now = 0, loopT = 0, lastTouch = -100;
  StitchMode mode = StitchMode.still;
  double _modeAt = 0;
  double _chipFrom = _M.restThread.toDouble(),
      _chipTo = _M.restThread.toDouble(),
      _chipAt = -100;
  (double, double, double, double, double) needle = (0, 0, 0, 0, 0);
  late StitchUserName user;
  int _lastScript = -1, _lastChip = -1;

  /// Threshold events for the widget: the field's text and the chosen skein.
  String? pendingText;
  int? pendingThread;

  StitchUserName _userFor(
    CrossStitchLayout l,
    List<double> typedAt,
    int thread,
  ) => StitchUserName(
    layout: l,
    typedAt: typedAt,
    fromX: List.filled(l.count.length, 0.0),
    fromY: List.filled(l.count.length, 0.0),
    movedAt: -100,
    thread: thread,
    threadFrom: StitchArt.threads[thread].$2,
    threadAt: -100,
  );

  void setMode({required bool auto, required bool reduced}) {
    autoEnabled = auto;
    this.reduced = reduced;
    if (mode != StitchMode.user)
      mode = auto ? StitchMode.auto : StitchMode.still;
  }

  void step(double dt) {
    dt = math.min(.05, math.max(0, dt));
    final g = geo;
    if (g == null) return;
    final t = now += dt;
    if (mode == StitchMode.auto) loopT = (loopT + dt) % _M.loop;
    if (mode == StitchMode.user &&
        autoEnabled &&
        !focused &&
        t - lastTouch > 2) {
      mode = StitchMode.back;
      _modeAt = t;
      pendingText = _M.restText;
      pendingThread = _M.restThread;
    }
    if (mode == StitchMode.back && t - _modeAt >= returnFor) {
      mode = StitchMode.auto;
      loopT = 0;
      _lastScript = -1;
      _lastChip = -1;
    }
    if (mode == StitchMode.user || mode == StitchMode.back) {
      user.update(t);
      final target = user.needleTarget(g);
      final k = 1 - math.exp(-dt * (target.$5 > .5 ? 26 : 9));
      needle = (
        needle.$1 + (target.$1 - needle.$1) * k,
        needle.$2 + (target.$2 - needle.$2) * k,
        target.$3,
        target.$4,
        target.$5,
      );
    }
    if (mode == StitchMode.auto) _script();
  }

  /// The loop's threshold events at [loopT].
  void _script() {
    final i = _M.scriptIndex(loopT);
    if (i != _lastScript) {
      _lastScript = i;
      pendingText = _M.textScript[i].$2;
    }
    final c = _M.chipPosition(loopT).round();
    if (c != _lastChip) {
      _lastChip = c;
      pendingThread = c;
    }
  }

  /// Shows the loop at [t] (a still for previews).
  void preview(double t) {
    mode = StitchMode.auto;
    loopT = t % _M.loop;
    _lastScript = -1;
    _lastChip = -1;
    _script();
  }

  bool get wantsFrames {
    switch (mode) {
      case StitchMode.auto:
      case StitchMode.back:
        return true;
      case StitchMode.still:
        return false;
      case StitchMode.user:
        if (autoEnabled) return true;
        if (now - lastTouch < 1) return true;
        user.update(now);
        if (user.stitching) return true;
        final g = geo;
        return g != null &&
            ((needle.$1 - g.parkX).abs() > .3 ||
                (needle.$2 - g.parkY).abs() > .3);
    }
  }

  double get returnK => mode == StitchMode.back
      ? _M.easeInOut(_M.seg(now, _modeAt, _modeAt + returnFor))
      : 0;

  double _chipSpring(double t) {
    if (_chipAt < -50) return _chipTo;
    const zeta = .75, w0 = 15.3;
    final wd = w0 * math.sqrt(1 - zeta * zeta);
    final u = math.max(0.0, t - _chipAt);
    return _chipTo +
        (_chipFrom - _chipTo) *
            math.exp(-zeta * w0 * u) *
            (math.cos(wd * u) + zeta * w0 / wd * math.sin(wd * u));
  }

  double get chipPos {
    switch (mode) {
      case StitchMode.auto:
        return _M.chipPosition(loopT);
      case StitchMode.still:
      case StitchMode.user:
        return _chipSpring(now);
      case StitchMode.back:
        final c = _chipSpring(now);
        return c + (_M.restThread - c) * returnK;
    }
  }

  /// The stitch counter: (done, total).
  (double, double) get counts {
    final b = borderCount;
    final rn = restL.total.toDouble(), sn = secondL.total.toDouble();
    switch (mode) {
      case StitchMode.auto:
        final t = loopT;
        return (
          b + _M.restPresent(t, rn) + _M.secondPresent(t, sn),
          b + rn + (sn - rn) * _M.totalBlend(t),
        );
      case StitchMode.still:
        return (b + rn, b + rn);
      case StitchMode.user:
      case StitchMode.back:
        user.update(now, whole: reduced);
        final done = b + user.worked(), total = b + user.layout.total;
        final k = returnK;
        return (done + (b + rn - done) * k, total + (b + rn - total) * k);
    }
  }

  /// Hands the screen to the user: the name on the cloth becomes theirs, mid-stitch if it was.
  void takeOver(String shown, int current) {
    final t = now;
    lastTouch = t;
    if (mode == StitchMode.user) return;
    final l = CrossStitchFont.layout(shown);
    final which = shown == _M.secondText ? 1 : (shown == _M.restText ? 0 : -1);
    final lt = loopT;
    final total = l.total.toDouble();
    final present = mode == StitchMode.auto
        ? (which == 1
              ? _M.secondPresent(lt, total)
              : (which == 0 ? _M.restPresent(lt, total) : total))
        : total;
    final typedAt = <double>[];
    for (var i = 0; i < l.count.length; i++) {
      final frac = l.count[i] == 0
          ? 1.0
          : math.min(1.0, math.max(0.0, (present - l.first[i]) / l.count[i]));
      typedAt.add(
        t -
            frac * StitchUserName.stitchDuration(l.count[i]) -
            (frac >= 1 ? 1 : 0),
      );
    }
    user = _userFor(l, typedAt, current);
    _chipFrom = _chipTo = current.toDouble();
    _chipAt = -100;
    final g = geo;
    if (g != null) {
      if (mode == StitchMode.auto) {
        final n = StitchArt.autoNeedle(lt, g, restL, secondL);
        needle = (n.$1, n.$2, n.$5, n.$6, 0);
      } else if (mode != StitchMode.back) {
        needle = (g.parkX, g.parkY, g.parkX - 30, g.parkY, 0);
      }
    }
    mode = StitchMode.user;
  }

  void type(String next, String prevText) {
    final t = now;
    final prev = user;
    final l = CrossStitchFont.layout(next);
    final k =
        1 -
        _M.easeInOut(
          _M.seg(t, prev.movedAt, prev.movedAt + StitchUserName.glide),
        );
    final prevChars = prevText.runes.toList(), chars = next.runes.toList();
    final typedAt = <double>[], fromX = <double>[], fromY = <double>[];
    for (var i = 0; i < l.count.length; i++) {
      final same =
          i < prev.layout.count.length &&
          i < prevChars.length &&
          i < chars.length &&
          prevChars[i] == chars[i];
      typedAt.add(same ? prev.typedAt[i] : t);
      fromX.add(same ? prev.layout.col[i] + prev.fromX[i] * k - l.col[i] : 0);
      fromY.add(same ? prev.layout.row[i] + prev.fromY[i] * k - l.row[i] : 0);
    }
    user
      ..layout = l
      ..typedAt = typedAt
      ..fromX = fromX
      ..fromY = fromY
      ..movedAt = t;
    lastTouch = t;
  }

  void pickThread(int i) {
    final t = now;
    user
      ..threadFrom = user.colour(t)
      ..thread = i
      ..threadAt = t;
    _chipFrom = _chipSpring(t);
    _chipTo = i.toDouble();
    _chipAt = t;
    lastTouch = t;
  }

  void focusChanged(bool on) {
    focused = on;
    lastTouch = now;
  }
}
