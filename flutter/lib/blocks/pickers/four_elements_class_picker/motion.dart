import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

double _clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Smoothstep of a clamped value.
double fecEase(double v) {
  final u = _clamp(v);
  return u * u * (3 - 2 * u);
}

/// The tile's lift: a damped spring that overshoots a little and holds 1 from 0.65 s.
double fecLiftSpring(double age) {
  if (age >= .65) return 1;
  return math.max(
    0,
    math.min(
      1.045,
      1 -
          math.exp(-10 * age) *
              (math.cos(14 * age) + (10 / 14) * math.sin(14 * age)),
    ),
  );
}

/// How one tile's mark is drawn: the faint guide, the stroke that fades out, the stroke being
/// written, the tile's selection, its lift and the pen tip.
class FecCard {
  double guide = .44, oldProgress = 1, oldAlpha = 0, progress = 0, alpha = 0;
  double selection = 0, lift = 0, tip = 0;

  void clear() {
    guide = .44;
    oldProgress = 1;
    oldAlpha = 0;
    progress = 0;
    alpha = 0;
    selection = 0;
    lift = 0;
    tip = 0;
  }

  /// The mark written in full.
  void complete() {
    clear();
    guide = .13;
    progress = 1;
    alpha = 1;
  }

  void copy(FecCard o) {
    guide = o.guide;
    oldProgress = o.oldProgress;
    oldAlpha = o.oldAlpha;
    progress = o.progress;
    alpha = o.alpha;
    selection = o.selection;
    lift = o.lift;
    tip = o.tip;
  }
}

/// A whole frame of the picker (Swift's `FourElementsClassPickerPose`), written in place.
class FecPose {
  final cards = List.generate(4, (_) => FecCard(), growable: false);
  int selected = 0, detailFrom = 0, detailTo = 0;
  double detailMix = 1;

  void copy(FecPose o) {
    for (var i = 0; i < 4; i++) {
      cards[i].copy(o.cards[i]);
    }
    selected = o.selected;
    detailFrom = o.detailFrom;
    detailTo = o.detailTo;
    detailMix = o.detailMix;
  }

  void rest() {
    for (final c in cards) {
      c.clear();
    }
    cards[0]
      ..complete()
      ..selection = 1;
    selected = detailFrom = detailTo = 0;
    detailMix = 1;
  }

  void reduced(int index) {
    for (final c in cards) {
      c.complete();
    }
    cards[index].selection = 1;
    selected = detailFrom = detailTo = index;
    detailMix = 1;
  }

  void transition(
    int index,
    int previous,
    double progress,
    double tip,
    double lift,
    double previousLift,
  ) {
    for (final c in cards) {
      c.clear();
    }
    final selection = fecEase(progress / .6);
    cards[previous]
      ..oldAlpha = 1 - fecEase(progress / .65)
      ..selection = 1 - selection
      ..lift = previousLift * (1 - selection);
    cards[index]
      ..guide = .44 - .31 * fecEase(progress / .3)
      ..progress = progress
      ..alpha = 1
      ..selection = selection
      ..lift = lift
      ..tip = tip;
    selected = index;
    detailFrom = previous;
    detailTo = index;
    detailMix = progress;
  }

  /// A trace by hand towards [index], starting from the frame [base] (not this pose).
  void manual(
    FecPose base,
    int index,
    double progress,
    double tip,
    double lift,
  ) {
    final fade = fecEase(progress / .65);
    for (var i = 0; i < 4; i++) {
      final old = base.cards[i], c = cards[i];
      c.oldProgress = old.alpha >= old.oldAlpha
          ? old.progress
          : old.oldProgress;
      c.oldAlpha = math.max(old.alpha, old.oldAlpha) * (1 - fade);
      c.progress = old.progress;
      c.alpha = 0;
      c.guide = old.guide + (.44 - old.guide) * fade;
      c.selection = old.selection * (1 - fade);
      c.lift = old.lift * (1 - fade);
      c.tip = 0;
    }
    final b = base.cards[index];
    cards[index]
      ..guide = b.guide + (.13 - b.guide) * fade
      ..progress = progress
      ..alpha = 1
      ..selection = b.selection + (1 - b.selection) * fade
      ..lift = b.lift + (lift - b.lift) * fade
      ..tip = tip;
    final previous = base.detailMix < .5 ? base.detailFrom : base.detailTo;
    selected = index;
    detailFrom = previous;
    detailTo = index;
    detailMix = fecEase((progress - .75) / .25);
  }

  /// Blends towards the rest frame (Ground written, selected) by [amount].
  void returningToRest(double amount) {
    if (amount <= 0) return;
    for (var i = 0; i < 4; i++) {
      final c = cards[i];
      final rest = i == 0;
      c.guide += ((rest ? .13 : .44) - c.guide) * amount;
      c.oldAlpha *= 1 - amount;
      c.progress += ((rest ? 1 : 0) - c.progress) * amount;
      c.alpha += ((rest ? 1 : 0) - c.alpha) * amount;
      c.selection += ((rest ? 1 : 0) - c.selection) * amount;
      c.lift *= 1 - amount;
      c.tip *= 1 - amount;
    }
    detailFrom = detailTo;
    detailTo = 0;
    detailMix = amount;
    selected = amount < .5 ? selected : 0;
  }

  /// The autoplay film at [raw] seconds: Breathe, Kindle, Flow, then back to Ground.
  void loop(double raw) {
    const period = 8.0;
    final t = (raw % period + period) % period;
    if (t < 1.4 || t >= 7.6) {
      rest();
      return;
    }
    final int index, previous;
    final double start, duration, detailStart, detailEnd;
    if (t < 2.15) {
      (index, previous, start, duration, detailStart, detailEnd) = (
        1,
        0,
        1.4,
        .65,
        1.9,
        2.15,
      );
    } else if (t < 2.9) {
      (index, previous, start, duration, detailStart, detailEnd) = (
        2,
        1,
        2.15,
        .65,
        2.65,
        2.9,
      );
    } else if (t < 5) {
      (index, previous, start, duration, detailStart, detailEnd) = (
        3,
        2,
        2.9,
        .9,
        3.65,
        3.95,
      );
    } else {
      (index, previous, start, duration, detailStart, detailEnd) = (
        0,
        3,
        5.0,
        1.1,
        5.95,
        6.25,
      );
    }
    final age = t - start;
    final raw01 = _clamp(age / duration);
    final progress = index == 1 || index == 2
        ? 1 - math.pow(1 - raw01, 3).toDouble()
        : fecEase(raw01);
    final tip = _clamp(age / .04) * (1 - _clamp((age - duration) / .12));
    transition(
      index,
      previous,
      progress,
      tip,
      4 * fecLiftSpring(age),
      previous == 0 ? 0 : 4,
    );
    detailMix = fecEase((t - detailStart) / (detailEnd - detailStart));
    if (t >= 6.25) cards[0].lift = 4 * (1 - fecEase((t - 6.25) / 1.35));
  }
}

/// One elemental mark in a 100 × 100 box: the exact path for the guide, and the same path sampled
/// along its length (24 points a curve) for the trims and the pen tip.
class FecMark {
  FecMark._(
    this.path,
    this._x,
    this._y,
    this._starts,
    this._d,
    this.length,
    this._lx,
    this._ly,
  );

  final Path path;
  final Float64List _x, _y, _d, _lx, _ly;
  final List<bool> _starts;
  final double length;

  /// Writes the part of the mark from [from] to [to] (shares of its length) into [out].
  void trim(Path out, double from, double to) {
    out.reset();
    final a = from * length, b = to * length;
    var pen = false;
    for (var i = 1; i < _x.length; i++) {
      if (_starts[i]) {
        pen = false;
        continue;
      }
      final d0 = _d[i - 1], d1 = _d[i];
      if (d1 < a) continue;
      if (d0 > b) break;
      final len = d1 - d0;
      final t0 = len > 0 ? _clamp((a - d0) / len) : 0.0,
          t1 = len > 0 ? _clamp((b - d0) / len) : 1.0;
      final dx = _x[i] - _x[i - 1], dy = _y[i] - _y[i - 1];
      if (!pen) {
        out.moveTo(_x[i - 1] + dx * t0, _y[i - 1] + dy * t0);
        pen = true;
      }
      out.lineTo(_x[i - 1] + dx * t1, _y[i - 1] + dy * t1);
    }
  }

  /// The point at [fraction] of the length.
  Offset point(double fraction) {
    final position = math.min(127.0, math.max(0.0, fraction * 127));
    final lower = position.floor(), upper = math.min(127, lower + 1);
    final u = position - lower;
    return Offset(
      _lx[lower] + (_lx[upper] - _lx[lower]) * u,
      _ly[lower] + (_ly[upper] - _ly[lower]) * u,
    );
  }

  static final all = [_ground(), _breathe(), _kindle(), _flow()];

  static FecMark _ground() =>
      (_Builder()
            ..move(50, 9)
            ..curve(17, 32, 16, 65, 50, 91)
            ..curve(84, 65, 83, 32, 50, 9)
            ..move(50, 21)
            ..curve(39, 42, 40, 63, 50, 81)
            ..circle(79, 14, 3.5))
          .finish();

  static FecMark _breathe() =>
      (_Builder()
            ..move(50, 40)
            ..curve(34, 43, 31, 56, 48, 64)
            ..curve(62, 71, 74, 75, 81, 82)
            ..curve(89, 91, 66, 96, 50, 78)
            ..curve(34, 96, 11, 91, 19, 82)
            ..curve(28, 72, 42, 70, 55, 63)
            ..curve(69, 54, 66, 43, 50, 40)
            ..circle(50, 25, 8))
          .finish();

  static FecMark _kindle() =>
      (_Builder()
            ..move(43, 92)
            ..curve(66, 72, 62, 53, 48, 35)
            ..curve(40, 23, 33, 15, 23, 12)
            ..move(20, 39)
            ..curve(36, 45, 47, 48, 73, 36)
            ..move(49, 60)
            ..curve(36, 74, 35, 83, 33, 92)
            ..circle(58, 16, 4.5)
            ..circle(80, 28, 3))
          .finish();

  static FecMark _flow() =>
      (_Builder()
            ..move(9, 66)
            ..curve(22, 25, 37, 29, 49, 55)
            ..curve(62, 83, 77, 82, 91, 43)
            ..move(14, 47)
            ..curve(29, 17, 44, 32, 55, 46)
            ..circle(84, 19, 3.5))
          .finish();
}

class _Builder {
  final path = Path();
  final xs = <double>[], ys = <double>[], ds = <double>[];
  final starts = <bool>[];
  double length = 0, cx = 0, cy = 0;

  void move(double x, double y) {
    cx = x;
    cy = y;
    path.moveTo(x, y);
    xs.add(x);
    ys.add(y);
    ds.add(length);
    starts.add(true);
  }

  void curve(double x1, double y1, double x2, double y2, double x, double y) {
    final sx = cx, sy = cy;
    path.cubicTo(x1, y1, x2, y2, x, y);
    for (var step = 1; step <= 24; step++) {
      final u = step / 24, v = 1 - u;
      final px =
          v * v * v * sx +
          3 * v * v * u * x1 +
          3 * v * u * u * x2 +
          u * u * u * x;
      final py =
          v * v * v * sy +
          3 * v * v * u * y1 +
          3 * v * u * u * y2 +
          u * u * u * y;
      length += math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
      xs.add(px);
      ys.add(py);
      ds.add(length);
      starts.add(false);
      cx = px;
      cy = py;
    }
  }

  void circle(double x, double y, double r) {
    final k = r * .5522847498;
    move(x, y - r);
    curve(x + k, y - r, x + r, y - k, x + r, y);
    curve(x + r, y + k, x + k, y + r, x, y + r);
    curve(x - k, y + r, x - r, y + k, x - r, y);
    curve(x - r, y - k, x - k, y - r, x, y - r);
  }

  FecMark finish() {
    final lx = Float64List(128), ly = Float64List(128);
    var cursor = 1;
    for (var step = 0; step < 128; step++) {
      final wanted = step / 127 * length;
      while (cursor < ds.length - 1 && ds[cursor] < wanted) {
        cursor++;
      }
      final previous = math.max(0, cursor - 1);
      final span = ds[cursor] - ds[previous];
      final u = span > 0 ? (wanted - ds[previous]) / span : 1.0;
      lx[step] = xs[previous] + (xs[cursor] - xs[previous]) * u;
      ly[step] = ys[previous] + (ys[cursor] - ys[previous]) * u;
    }
    return FecMark._(
      path,
      Float64List.fromList(xs),
      Float64List.fromList(ys),
      List.unmodifiable(starts),
      Float64List.fromList(ds),
      length,
      lx,
      ly,
    );
  }
}
