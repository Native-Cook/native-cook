import 'dart:math' as math;

import 'motion.dart';

typedef _M = TangramSnapModel;

/// Where the board, the well and the figures along the bottom sit (pt).
class TangramSnapLayout {
  TangramSnapLayout.empty()
    : unit = 0,
      boardX = 0,
      boardY = 0,
      looseX = 0,
      looseY = 0,
      thumbY = 0,
      width = 0,
      height = 0,
      insetTop = 0;

  factory TangramSnapLayout(
    double width,
    double height,
    double insetTop,
    double insetBottom,
  ) {
    final headerBottom = insetTop + 104;
    final thumbY = height - insetBottom - 38;
    final room = thumbY - 34 - headerBottom;
    // The board and the well stacked between the header and the figures, as large as fits.
    final unit = math.max(
      20.0,
      math.min(
        math.min(
          (width - 26) / (_M.looseHalfW * 2 + .9),
          (width - 40) / (_M.maxHalfW * 2),
        ),
        room / (_M.maxHalfH * 2 + _M.looseHalfH * 2 + 1.4),
      ),
    );
    final boardY = headerBottom + _M.maxHalfH * unit;
    final looseY = (boardY + _M.maxHalfH * unit + .5 * unit + thumbY - 34) / 2;
    return TangramSnapLayout._(
      unit,
      width / 2,
      boardY,
      width / 2 + .05 * unit,
      looseY,
      thumbY,
      width,
      height,
      insetTop,
    );
  }

  TangramSnapLayout._(
    this.unit,
    this.boardX,
    this.boardY,
    this.looseX,
    this.looseY,
    this.thumbY,
    this.width,
    this.height,
    this.insetTop,
  );

  final double unit, boardX, boardY, looseX, looseY, thumbY;
  final double width, height, insetTop;

  bool same(TangramSnapLayout o) =>
      unit == o.unit &&
      boardX == o.boardX &&
      boardY == o.boardY &&
      looseX == o.looseX &&
      looseY == o.looseY &&
      thumbY == o.thumbY &&
      width == o.width &&
      height == o.height &&
      insetTop == o.insetTop;
}

/// A slot's pose on screen: centre, turn and flip.
class TangramSnapPose {
  double x = 0, y = 0, angle = 0, flip = 0;
}

/// The pieces, the figure and its morphs, the autoPlay script and the gestures, stepped like the
/// Swift engine: whole ticks of 1/60 s, at most three a frame. Gestures arrive as counters with
/// their data and each tick handles every new one once.
class TangramSnapEngine {
  TangramSnapEngine({required bool auto, required this.reduced})
    : _looping = auto;

  static const tick = 1 / 60;
  static const maxTicks = 3;
  static const quarter = math.pi / 4;
  static const snap = 34.0;
  static const magnet = 64.0;
  static const magnetPull = .7;
  static const turnSlack = .3;
  static const throwTime = .09;
  static const scatterGap = .06;
  static const liftTime = .28;
  static const fillTime = 1.1;
  static const nextHold = 1.1;
  static const userHold = 5.0;
  static const panSlop = 2.0;
  static const tapTime = .5;
  static const doubleGap = .26;
  static const turnStart = .03;

  // Haptic requests, read and cleared by the view: light (snap), success, selection, soft.
  static const buzzSnap = 1;
  static const buzzSolved = 2;
  static const buzzSelect = 4;
  static const buzzSoft = 8;
  int events = 0;

  final bool reduced;
  bool _looping;
  bool get looping => _looping;
  TangramSnapLayout layout = TangramSnapLayout.empty();

  TangramSnapPieces pieces = TangramSnapPieces();
  TangramSnapPieces _rest = TangramSnapPieces();
  bool ready = false;
  int puzzle = 0, from = 0;
  double morph = 1;
  final _ax = List<double>.filled(7, 0), _ay = List<double>.filled(7, 0);
  final _aa = List<double>.filled(7, 0), _af = List<double>.filled(7, 0);
  final _bx = List<double>.filled(7, 0), _by = List<double>.filled(7, 0);
  final _ba = List<double>.filled(7, 0), _bf = List<double>.filled(7, 0);
  final _ride = List<bool>.filled(7, false);
  final _pa = List<double>.filled(7, 0), _pf = List<double>.filled(7, 0);
  final _qa = List<double>.filled(7, 0), _qf = List<double>.filled(7, 0);
  bool solved = false;
  double fill = 0, revealX = 0, revealY = 0;
  final _scatter = List<double>.filled(7, -1);
  final _lifted = List<double>.filled(7, 0);
  final pulse = List<double>.filled(7, -1);
  int held = -1;
  double _grabX = 0, _grabY = 0;
  int magnetSlot = -1;
  int _turning = -1;
  double _turnFrom = 0;
  int _carry = -1;
  double _carryX = 0, _carryY = 0, _carryA0 = 0, _carryA = 0, _carryAt = 0;
  double _apartIn = -1;
  final _seen = List<int>.filled(6, 0);

  double _acc = 0;
  double clock = 0;
  double hold = 0;

  int _downN = 0, _upN = 0, _tapN = 0, _dblN = 0, _turnN = 0, _turnEndN = 0;
  double _downX = 0, _downY = 0, _fingerX = 0, _fingerY = 0;
  double _upVX = 0, _upVY = 0, _tapX = 0, _tapY = 0, _dblX = 0, _dblY = 0;
  double _turnX = 0, _turnY = 0, _turnBy = 0;

  final _pose = TangramSnapPose();
  final _pose2 = TangramSnapPose();
  final _pts = List<double>.filled(8, 0);

  void setAuto(bool auto) {
    if (auto == _looping) return;
    _looping = auto;
    hold = 0;
    clock = 0;
  }

  /// A new size starts the board over.
  void setLayout(
    double width,
    double height,
    double insetTop,
    double insetBottom,
  ) {
    final l = TangramSnapLayout(width, height, insetTop, insetBottom);
    if (l.same(layout)) return;
    layout = l;
    ready = false;
  }

  int get placedCount {
    var n = 0;
    for (final s in pieces.slot) {
      if (s >= 0) n++;
    }
    return n;
  }

  // MARK: Slots

  /// Slot `k` of silhouette `p` on screen, at its first listed pose, into [out].
  TangramSnapPose slotAt(int p, int k, TangramSnapPose out) {
    final slot = _M.silhouettes[p].slots[k];
    out
      ..x = layout.boardX + slot.x * layout.unit
      ..y = layout.boardY + slot.y * layout.unit
      ..angle = slot.turns[0] * math.pi / 4
      ..flip = slot.flips[0].toDouble();
    return out;
  }

  static double easeInOut(double t) {
    final u = math.min(1.0, math.max(0.0, t));
    return u < .5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;
  }

  static double smooth(double t) {
    final u = math.min(1.0, math.max(0.0, t));
    return u * u * (3 - 2 * u);
  }

  double get morphEase => reduced ? smooth(morph) : easeInOut(morph);

  /// Where slot `k` is drawn now: settled, or partway through a morph.
  TangramSnapPose slotNow(int k, TangramSnapPose out) {
    if (morph >= 1) return slotAt(puzzle, k, out);
    final e = morphEase;
    return out
      ..x = _ax[k] + (_bx[k] - _ax[k]) * e
      ..y = _ay[k] + (_by[k] - _ay[k]) * e
      ..angle = _aa[k] + (_ba[k] - _aa[k]) * e
      ..flip = _af[k] + (_bf[k] - _af[k]) * e;
  }

  /// Corners of shape `k` at a pose, with the flip drawn as a squeeze of the local x (cos π·flip),
  /// written into [out]; returns the number of floats.
  static int corners(
    int k,
    double x,
    double y,
    double angle,
    double flip,
    double unit,
    double grow,
    List<double> out,
  ) {
    final shape = _M.shapes[k];
    final c = math.cos(angle), s = math.sin(angle);
    final sx = math.cos(math.pi * flip);
    for (var i = 0; i < shape.length; i += 2) {
      final lx = shape[i] * unit * grow * sx;
      final ly = shape[i + 1] * unit * grow;
      out[i] = x + lx * c - ly * s;
      out[i + 1] = y + lx * s + ly * c;
    }
    return shape.length;
  }

  // MARK: Moves

  void _sendHome(int i, double delay) {
    pieces.slot[i] = -1;
    _scatter[i] = delay;
  }

  void _unsnap(int i) {
    if (pieces.slot[i] < 0) return;
    pieces.slot[i] = -1;
    if (solved) solved = false;
  }

  bool _trySnap(int i, double x, double y, bool user) {
    if (morph < 1) return false;
    final p = pieces;
    final sil = _M.silhouettes[puzzle];
    final flip = p.tf[i] > .5 ? 1 : 0;
    var best = -1;
    var bestD = snap;
    for (var k = 0; k < sil.slots.length; k++) {
      if (_M.pieces[k] != _M.pieces[i]) continue;
      var taken = false;
      for (var j = 0; j < 7; j++) {
        if (j != i && p.slot[j] == k) taken = true;
      }
      if (taken || !_M.turnMatches(sil.slots[k], p.ta[i], flip, turnSlack)) {
        continue;
      }
      final at = slotAt(puzzle, k, _pose);
      final dx = at.x - x, dy = at.y - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < bestD) {
        bestD = d;
        best = k;
      }
    }
    if (best < 0) return false;
    final pose = _M.slotPose(sil.slots[best], p.ta[i], flip, false);
    if (pose == null) return false;
    final at = slotAt(puzzle, best, _pose);
    p.slot[i] = best;
    p.mode[i] = 2;
    p.tx[i] = at.x;
    p.ty[i] = at.y;
    p.ta[i] = pose.$1;
    p.tl[i] = 0;
    pulse[best] = 0;
    if (user) events |= buzzSnap;
    if (!p.slot.contains(-1) && !solved) {
      solved = true;
      revealX = at.x;
      revealY = at.y;
      if (user) events |= buzzSolved;
    }
    return true;
  }

  void _startMorph(int to, bool keepSolved) {
    final p = pieces;
    final previous = puzzle;
    for (var k = 0; k < 7; k++) {
      final a = slotNow(k, _pose);
      _ax[k] = a.x;
      _ay[k] = a.y;
      _aa[k] = a.angle;
      _af[k] = a.flip;
      final b = slotAt(to, k, _pose2);
      final pose = _M.slotPose(
        _M.silhouettes[to].slots[k],
        a.angle,
        a.flip > .5 ? 1 : 0,
        true,
      )!;
      _bx[k] = b.x;
      _by[k] = b.y;
      _ba[k] = pose.$1;
      _bf[k] = pose.$2.toDouble();
    }
    final carrying = keepSolved && solved;
    for (var i = 0; i < 7; i++) {
      _ride[i] = false;
      if (carrying && p.slot[i] >= 0) {
        final k = p.slot[i];
        _ride[i] = true;
        _pa[i] = p.ta[i];
        _pf[i] = p.tf[i];
        final pose = _M.slotPose(
          _M.silhouettes[to].slots[k],
          p.ta[i],
          p.tf[i] > .5 ? 1 : 0,
          true,
        )!;
        _qa[i] = pose.$1;
        _qf[i] = pose.$2.toDouble();
        p.mode[i] = 1;
      } else {
        _unsnap(i);
        _sendHome(i, scatterGap * i);
      }
    }
    if (!carrying && solved) solved = false;
    from = previous;
    puzzle = to;
    morph = to == previous && !carrying ? 1 : 0;
  }

  /// The topmost piece under (x, y), or the nearest within reach.
  int _pieceAt(double x, double y) {
    final p = pieces;
    final unit = layout.unit;
    for (var k = p.order.length - 1; k >= 0; k--) {
      final i = p.order[k];
      final n = corners(
        i,
        p.x[i],
        p.y[i],
        p.angle[i],
        p.flip[i],
        unit,
        1.08,
        _pts,
      );
      if (_M.insideConvex(_pts, x, y, n)) return i;
    }
    var best = -1;
    var bestD = unit * .55;
    for (var i = 0; i < 7; i++) {
      final dx = p.x[i] - x, dy = p.y[i] - y;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < bestD) {
        bestD = d;
        best = i;
      }
    }
    return best;
  }

  void _dropCarry() {
    final i = _carry;
    if (i < 0) return;
    final p = pieces;
    p.mode[i] = 0;
    p.tx[i] = p.x[i];
    p.ty[i] = p.y[i];
    p.ta[i] = tangramSnapRound(p.ta[i] / quarter) * quarter;
    p.tf[i] = p.tf[i] > .5 ? 1 : 0;
    p.tl[i] = 0;
    _carry = -1;
  }

  void _touched() {
    hold = userHold;
    _dropCarry();
  }

  void _handleInput() {
    final p = pieces;
    const q = quarter;
    final unit = layout.unit;
    if (_downN != _seen[0]) {
      _seen[0] = _downN;
      _touched();
      final i = _pieceAt(_downX, _downY);
      if (i >= 0 && morph >= 1) {
        _unsnap(i);
        _scatter[i] = -1;
        held = i;
        _grabX = p.x[i] - _downX;
        _grabY = p.y[i] - _downY;
        _fingerX = _downX;
        _fingerY = _downY;
        p.mode[i] = 1;
        p.tl[i] = 1;
        p.raise(i);
      }
    }
    if (_turnN != _seen[3]) {
      _seen[3] = _turnN;
      _touched();
      // Not during a morph: a piece riding it must keep its slot.
      final i = morph < 1 ? -1 : (held >= 0 ? held : _pieceAt(_turnX, _turnY));
      _turning = i;
      if (i >= 0) {
        _unsnap(i);
        _turnFrom = p.ta[i];
      }
    }
    if (_turning >= 0) {
      p.ta[_turning] = _turnFrom + (reduced ? 0 : 1) * _turnBy;
      if (reduced) {
        p.ta[_turning] = _turnFrom + tangramSnapRound(_turnBy / q) * q;
      }
    }
    if (_turnEndN != _seen[4]) {
      _seen[4] = _turnEndN;
      final i = _turning;
      _turning = -1;
      if (i >= 0) {
        p.ta[i] = tangramSnapRound(p.ta[i] / q) * q;
        events |= buzzSelect;
        if (held != i) _trySnap(i, p.tx[i], p.ty[i], true);
      }
    }
    if (_upN != _seen[1]) {
      _seen[1] = _upN;
      final i = held;
      held = -1;
      magnetSlot = -1;
      if (i >= 0) {
        p.mode[i] = 0;
        p.tl[i] = 0;
        if (_turning != i) p.ta[i] = tangramSnapRound(p.ta[i] / q) * q;
        // The finger's speed carries on into the spring, and decides where it settles.
        final vx = reduced ? 0.0 : _upVX;
        final vy = reduced ? 0.0 : _upVY;
        p.vx[i] = vx;
        p.vy[i] = vy;
        final gx = p.tx[i] + vx * throwTime;
        final gy = p.ty[i] + vy * throwTime;
        if (!_trySnap(i, p.tx[i], p.ty[i], true) &&
            !_trySnap(i, gx, gy, true)) {
          final m = unit * .6;
          p.tx[i] = math.min(layout.width - m, math.max(m, gx));
          p.ty[i] = math.min(
            layout.thumbY - 30,
            math.max(layout.insetTop + 40, gy),
          );
        }
      }
    }
    if (_tapN != _seen[2]) {
      _seen[2] = _tapN;
      _touched();
      // The figures along the bottom: tap one to morph into it.
      if ((_tapY - layout.thumbY).abs() < 30) {
        final k = tangramSnapRound(
          (_tapX - layout.width / 2) / 64 + 1.5,
        ).toInt();
        if (k >= 0 &&
            k < _M.silhouettes.length &&
            (_tapX - (layout.width / 2 + (k - 1.5) * 64)).abs() < 30 &&
            k != puzzle &&
            morph >= 1) {
          final wasSolved = solved;
          _startMorph(k, true);
          if (wasSolved) _apartIn = _M.morphTime + nextHold;
          events |= buzzSoft;
        }
      } else {
        final i = _pieceAt(_tapX, _tapY);
        if (i >= 0 && morph >= 1) {
          _unsnap(i);
          p.ta[i] = tangramSnapRound(p.ta[i] / q) * q + q;
          p.raise(i);
          events |= buzzSelect;
          _trySnap(i, p.tx[i], p.ty[i], true);
        }
      }
    }
    if (_dblN != _seen[5]) {
      _seen[5] = _dblN;
      _touched();
      final i = _pieceAt(_dblX, _dblY);
      if (i >= 0 && morph >= 1) {
        _unsnap(i);
        p.tf[i] = p.tf[i] > .5 ? 0 : 1;
        p.raise(i);
        events |= buzzSelect;
        _trySnap(i, p.tx[i], p.ty[i], true);
      }
    }
    // The held piece follows the finger, pulled towards a matching slot when it is close.
    if (held >= 0) {
      final i = held;
      var tx = _fingerX + _grabX;
      var ty = _fingerY + _grabY;
      magnetSlot = -1;
      final sil = _M.silhouettes[puzzle];
      final flip = p.tf[i] > .5 ? 1 : 0;
      for (var k = 0; k < sil.slots.length && morph >= 1; k++) {
        if (_M.pieces[k] != _M.pieces[i] ||
            !_M.turnMatches(sil.slots[k], p.ta[i], flip, turnSlack)) {
          continue;
        }
        var taken = false;
        for (var j = 0; j < 7; j++) {
          if (j != i && p.slot[j] == k) taken = true;
        }
        if (taken) continue;
        final at = slotAt(puzzle, k, _pose);
        final dx = at.x - tx, dy = at.y - ty;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < magnet) {
          final pull = magnetPull * math.pow(1 - d / magnet, 1.5);
          tx += (at.x - tx) * pull;
          ty += (at.y - ty) * pull;
          magnetSlot = k;
          break;
        }
      }
      p.tx[i] = tx;
      p.ty[i] = ty;
    }
  }

  /// autoPlay: the script between `before` and `t`.
  void _script(double before, double t) {
    final p = pieces;
    for (var i = 0; i < 7; i++) {
      final at = _M.placeFrom + _M.placeEvery * i;
      if (before < at &&
          t >= at &&
          puzzle == 0 &&
          morph >= 1 &&
          p.slot[i] < 0) {
        final pose = _M.slotPose(
          _M.silhouettes[0].slots[i],
          p.ta[i],
          p.tf[i] > .5 ? 1 : 0,
          true,
        )!;
        _carry = i;
        _carryX = p.x[i];
        _carryY = p.y[i];
        _carryA0 = p.ta[i];
        _carryA = pose.$1;
        _carryAt = at;
        p.mode[i] = 1;
        p.tl[i] = 1;
        p.tf[i] = pose.$2.toDouble();
        p.raise(i);
      }
    }
    if (_carry >= 0) {
      final i = _carry;
      final u = (t - _carryAt) / _M.placeTime;
      final at = slotAt(0, i, _pose);
      if (u >= 1) {
        p.ta[i] = _carryA;
        _carry = -1;
        p.mode[i] = 0;
        p.tx[i] = at.x;
        p.ty[i] = at.y;
        _trySnap(i, at.x, at.y, false);
      } else {
        final e = easeInOut(u);
        // An arc: up off the well and down into the slot.
        p.tx[i] = _carryX + (at.x - _carryX) * e;
        p.ty[i] =
            _carryY +
            (at.y - _carryY) * e -
            math.sin(math.pi * e) * layout.unit * .6;
        p.ta[i] = _carryA0 + (_carryA - _carryA0) * math.min(1, e * 1.3);
      }
    }
    if (before < _M.morphAt && t >= _M.morphAt && solved) {
      _startMorph(_M.autoSecond, true);
    }
    if (before < _M.resetAt && t >= _M.resetAt) _startMorph(0, false);
  }

  /// One fixed step of 1/60 s.
  void step() {
    final p = pieces;
    const dt = tick;
    _handleInput();
    if (hold > 0) {
      if (held < 0 && _turning < 0) hold -= dt;
      // Back to the loop: take the figure apart and start from the empty cat again.
      if (hold <= 0 && _looping) clock = _M.resetAt - dt;
    } else if (_looping) {
      final before = clock;
      var t = before + dt;
      if (t >= _M.loop) {
        t -= _M.loop;
        p.copyFrom(_rest);
        puzzle = 0;
        morph = 1;
        fill = 0;
        solved = false;
        _scatter.fillRange(0, 7, -1);
        _lifted.fillRange(0, 7, 0);
        pulse.fillRange(0, 7, -1);
        _ride.fillRange(0, 7, false);
        _carry = -1;
        _apartIn = -1;
      }
      clock = t;
      _script(before, t);
    }
    if (_apartIn > 0) {
      _apartIn -= dt;
      if (_apartIn <= 0) _startMorph(puzzle, false);
    }
    // The morph, and the pieces riding it.
    if (morph < 1) {
      morph = math.min(1, morph + dt / (reduced ? .3 : _M.morphTime));
      final e = morphEase;
      for (var i = 0; i < 7; i++) {
        if (!_ride[i]) continue;
        final k = p.slot[i];
        if (k < 0) {
          _ride[i] = false;
          p.mode[i] = 0;
          continue;
        }
        final at = slotNow(k, _pose);
        p.tx[i] = at.x;
        p.ty[i] = at.y;
        p.ta[i] = _pa[i] + (_qa[i] - _pa[i]) * e;
        p.tf[i] = _pf[i] + (_qf[i] - _pf[i]) * e;
        if (morph >= 1) {
          p.mode[i] = 2;
          p.ta[i] = _qa[i];
          p.tf[i] = _qf[i];
          _ride[i] = false;
        }
      }
    }
    // Pieces flying home, one after another, lifted on the way.
    for (var i = 0; i < 7; i++) {
      if (_scatter[i] >= 0) {
        _scatter[i] -= dt;
        if (_scatter[i] < 0) {
          final home = _M.loose[i];
          p.mode[i] = 0;
          p.tx[i] = layout.looseX + home[0] * layout.unit;
          p.ty[i] = layout.looseY + home[1] * layout.unit;
          p.ta[i] = _M.nearestTurn(home[2] * math.pi / 4, p.ta[i]);
          p.tf[i] = home[3];
          p.tl[i] = 1;
          _lifted[i] = liftTime;
          _scatter[i] = -1;
        }
      }
      if (_lifted[i] > 0) {
        _lifted[i] -= dt;
        if (_lifted[i] <= 0 && held != i && _carry != i) p.tl[i] = 0;
      }
      if (pulse[i] >= 0) {
        pulse[i] += dt;
        if (pulse[i] > .6) pulse[i] = -1;
      }
    }
    final goal = solved ? 1.0 : 0.0;
    fill = goal > fill
        ? math.min(1, fill + dt / fillTime)
        : math.max(0, fill - dt / (fillTime * .6));
    p.step(dt, calm: reduced);
  }

  /// Lays the pieces out in the well and starts the script from t = 0.
  void setUp() {
    final l = layout;
    final p = TangramSnapPieces();
    for (var i = 0; i < 7; i++) {
      final home = _M.loose[i];
      p.x[i] = l.looseX + home[0] * l.unit;
      p.y[i] = l.looseY + home[1] * l.unit;
      p.angle[i] = home[2] * math.pi / 4;
      p.flip[i] = home[3];
      p.tx[i] = p.x[i];
      p.ty[i] = p.y[i];
      p.ta[i] = p.angle[i];
      p.tf[i] = p.flip[i];
    }
    final r = TangramSnapPieces()..copyFrom(p);
    pieces = p;
    _rest = r;
    puzzle = 0;
    from = 0;
    morph = 1;
    for (final a in [
      _ax,
      _ay,
      _aa,
      _af,
      _bx,
      _by,
      _ba,
      _bf,
      _pa,
      _pf,
      _qa,
      _qf,
    ]) {
      a.fillRange(0, 7, 0);
    }
    _ride.fillRange(0, 7, false);
    solved = false;
    fill = 0;
    revealX = l.boardX;
    revealY = l.boardY;
    _scatter.fillRange(0, 7, -1);
    _lifted.fillRange(0, 7, 0);
    pulse.fillRange(0, 7, -1);
    held = -1;
    _grabX = _grabY = 0;
    magnetSlot = -1;
    _turning = -1;
    _turnFrom = 0;
    _carry = -1;
    _carryX = _carryY = _carryA0 = _carryA = _carryAt = 0;
    _apartIn = -1;
    _seen
      ..[0] = _downN
      ..[1] = _upN
      ..[2] = _tapN
      ..[3] = _turnN
      ..[4] = _turnEndN
      ..[5] = _dblN;
    clock = 0;
    ready = true;
  }

  /// One display frame of `elapsed` seconds. Returns whether it ticked.
  bool frame(double elapsed) {
    if (layout.width == 0) return false;
    _realTime += elapsed;
    _firePendingTap();
    if (!ready) setUp();
    final dt = math.min(elapsed, maxTicks * tick);
    var pending = _acc + dt;
    var ticks = 0;
    while (pending >= tick && ticks < maxTicks) {
      step();
      pending -= tick;
      ticks++;
    }
    _acc = math.min(pending, tick);
    return ticks > 0;
  }

  /// Whether nothing moves and nothing is pending: the clock may sleep.
  bool get still =>
      ready &&
      !_looping &&
      held < 0 &&
      _turning < 0 &&
      _carry < 0 &&
      morph >= 1 &&
      _apartIn <= 0 &&
      _pendingTap == null &&
      _fingers.isEmpty &&
      _downN == _seen[0] &&
      _upN == _seen[1] &&
      _tapN == _seen[2] &&
      _turnN == _seen[3] &&
      _turnEndN == _seen[4] &&
      _dblN == _seen[5] &&
      !_scatter.any((s) => s >= 0) &&
      !_lifted.any((s) => s > 0) &&
      !pulse.any((s) => s >= 0) &&
      (fill == 0 || fill == 1) &&
      pieces.settled;

  // MARK: Gestures

  void _panBegin(double x, double y) {
    _downX = x;
    _downY = y;
    _downN++;
  }

  void _panUpdate(double x, double y, double vx, double vy) {
    _fingerX = x;
    _fingerY = y;
    _upVX = vx;
    _upVY = vy;
  }

  void _panFinalize(bool success) {
    if (!success) {
      _upVX = 0;
      _upVY = 0;
    }
    _upN++;
  }

  // MARK: Raw touches from the view

  double _realTime = 0;
  final _fingers = <int, (double, double)>{};
  int _firstFinger = -1;
  double _startX = 0, _startY = 0, _startAt = 0;
  bool _panActive = false, _multi = false, _turnActive = false;
  double _turnLast = 0, _turnSum = 0;
  (double, double, double, double)? _pendingTap;

  /// Display time the engine has seen (s), for timing taps.
  double get realTime => _realTime;

  void _firePendingTap() {
    final p = _pendingTap;
    if (p != null && _realTime >= p.$3) {
      _pendingTap = null;
      _tapX = p.$1;
      _tapY = p.$2;
      _tapN++;
    }
  }

  (double, double, double)? _twoFingerAngle() {
    if (_fingers.length < 2) return null;
    final ids = _fingers.keys.toList()..sort();
    final a = _fingers[ids[0]]!, b = _fingers[ids[1]]!;
    return (
      math.atan2(b.$2 - a.$2, b.$1 - a.$1),
      (a.$1 + b.$1) / 2,
      (a.$2 + b.$2) / 2,
    );
  }

  void touchDown(int id, double x, double y) {
    _fingers[id] = (x, y);
    if (_fingers.length == 1) {
      _firstFinger = id;
      _startX = x;
      _startY = y;
      _startAt = _realTime;
      _panActive = false;
      _multi = false;
      _turnActive = false;
      _panBegin(x, y);
    } else {
      _multi = true;
      final a = _twoFingerAngle();
      if (a != null) {
        _turnLast = a.$1;
        _turnSum = 0;
      }
    }
  }

  void touchMove(int id, double x, double y, double vx, double vy) {
    if (!_fingers.containsKey(id)) return;
    _fingers[id] = (x, y);
    if (id == _firstFinger) {
      final dx = x - _startX, dy = y - _startY;
      if (!_panActive && dx * dx + dy * dy >= panSlop * panSlop) {
        _panActive = true;
      }
      if (_panActive) _panUpdate(x, y, vx, vy);
    }
    if (_fingers.length >= 2) {
      final a = _twoFingerAngle()!;
      var d = a.$1 - _turnLast;
      if (d > math.pi) d -= 2 * math.pi;
      if (d < -math.pi) d += 2 * math.pi;
      _turnLast = a.$1;
      _turnSum += d;
      if (!_turnActive && _turnSum.abs() >= turnStart) {
        _turnActive = true;
        _turnX = a.$2;
        _turnY = a.$3;
        _turnBy = 0;
        _turnN++;
      }
      if (_turnActive) _turnBy = _turnSum;
    }
  }

  void touchUp(int id, double x, double y, double vx, double vy) {
    if (_fingers.remove(id) == null) return;
    if (_fingers.length < 2 && _turnActive) {
      _turnActive = false;
      _turnEndN++;
    }
    if (_fingers.isNotEmpty) return;
    if (_panActive) {
      _upVX = vx;
      _upVY = vy;
      _panFinalize(true);
    } else {
      _panFinalize(false);
      if (!_multi && _realTime - _startAt <= tapTime) {
        // A second tap soon after the first makes a double tap; a lone tap waits for it.
        final p = _pendingTap;
        if (p != null && _startAt <= p.$4) {
          _pendingTap = null;
          _dblX = x;
          _dblY = y;
          _dblN++;
        } else {
          _pendingTap = (x, y, _realTime + doubleGap, _realTime + doubleGap);
        }
      }
    }
    _panActive = false;
    _firstFinger = -1;
  }

  void touchCancel() {
    _fingers.clear();
    if (_turnActive) {
      _turnActive = false;
      _turnEndN++;
    }
    _panFinalize(false);
    _panActive = false;
    _firstFinger = -1;
  }
}
