import 'dart:math' as math;

import 'data.dart';

/*
 The loop as a pure function of time (Swift's MentionAutocompleteMotion).

 Timeline (s)          what happens
 0.00 – 0.85           rest: empty composer
 0.55                  ghost tap on the composer
 0.85 – 1.21           "cc @" typed; the "@" opens the popover, which grows out of the caret
 1.60 – 1.96           "may" typed one letter at a time; rows filter and re-rank on springs
 2.45                  ghost tap on Maya Okafor
 2.50 – 2.95           "@may" morphs into the chip "@Maya Okafor" and a space; the popover shrinks
 3.10 – 4.00           "for review" typed after the space
 5.00 – 5.50           Backspace deletes "for review", then the space
 5.75                  Backspace on the chip selects it
 6.30 – 6.75           Backspace again breaks it back into text
 6.90 – 7.75           the line is deleted, faster and faster
 7.75 – 9.00           rest
*/

/// How the chip is drawn at a step: grown from letters, a chip, selected, or breaking into text.
enum MentionChipMode { none, morph, chip, selected, breaking }

class MentionStep {
  const MentionStep(this.doc, this.query, this.chip);
  final MentionDoc doc;

  /// The mention being typed, for the popover; null while it is closed.
  final String? query;
  final MentionChipMode chip;
}

class MentionPose {
  double focus = 0, caret = 0, placeholder = 1, send = 0, pop = 0, count = 0;
  final rowY = List<double>.filled(MentionData.people.length, 0);
  final rowA = List<double>.filled(MentionData.people.length, 0);
  double morph = 1, select = 0, breakUp = 0;
}

class MentionDot {
  int target = 0;
  double alpha = 0, scale = 1;
}

abstract final class MentionMotion {
  static const loop = 9.0;
  static const idle = 2.0;
  static const returnLen = 0.7;

  /// Loop time shown, still, under reduced motion: the composed message with its chip.
  static const tStill = 4.5;

  static const picked = 2; // Maya Okafor
  static const prefix = 'cc ';
  static const token = '@may';
  static const suffix = 'for review';
  static final label = MentionData.people[picked].mention;
  static const chipStart = prefix.length;
  static const morphFrom = token;

  static const fieldTap = 0.55;
  static const focusAt = 0.6;
  static const typeAt = 0.85;
  static const typeGap = 0.12;
  static const atAt = typeAt + 3 * typeGap;
  static const queryAt = 1.6;
  static const queryGap = 0.18;
  static const pickAt = 2.45;
  static const chipAt = 2.5;
  static const morphLen = 0.45;
  static const morphDone = 3.0;
  static const suffixAt = 3.1;
  static const suffixGap = 0.09;
  static const deleteAt = 5.0;
  static const deleteGap = 0.05;
  static const selectAt = 5.75;
  static const selectLen = 0.16;
  static const breakAt = 6.3;
  static const breakLen = 0.45;
  static const clearAt = 6.9;
  static const clearEnd = 7.75;
  static const blurAt = 7.95;

  static const rowH = 54.0;
  static const popHead = 30.0;
  static const popPad = 6.0;
  static const rowMove = 0.36;

  /// How long the thread takes to make room for a sent message (and to give it back).
  static const sendLen = 0.3;
  static const popMaxH = popHead + popPad * 2 + MentionData.maxRows * rowH;

  static MentionDoc _chipDoc(String text, int selected) => MentionDoc(text, [
    MentionChip(chipStart, label.length, picked),
  ], selected);

  static final _built = _build();
  static List<MentionStep> get script => _built.$1;
  static List<double> get times => _built.$2;

  static (List<MentionStep>, List<double>) _build() {
    final steps = <MentionStep>[
      const MentionStep(MentionDoc.empty, null, MentionChipMode.none),
    ];
    final times = <double>[-1];
    void push(double at, MentionStep s) {
      steps.add(s);
      times.add(at);
    }

    const typed = prefix + token;
    for (var k = 1; k <= typed.length; k++) {
      final text = typed.substring(0, k);
      final at = k <= prefix.length + 1
          ? typeAt + (k - 1) * typeGap
          : queryAt + (k - prefix.length - 2) * queryGap;
      final open = k >= prefix.length + 1;
      push(
        at,
        MentionStep(
          MentionDoc(text, const [], -1),
          open ? text.substring(prefix.length + 1) : null,
          MentionChipMode.none,
        ),
      );
    }
    final base = prefix + label;
    final spaced = '$base ';
    push(
      chipAt,
      MentionStep(_chipDoc(spaced, -1), null, MentionChipMode.morph),
    );
    push(
      morphDone,
      MentionStep(_chipDoc(spaced, -1), null, MentionChipMode.chip),
    );
    for (var k = 1; k <= suffix.length; k++) {
      push(
        suffixAt + (k - 1) * suffixGap,
        MentionStep(
          _chipDoc(spaced + suffix.substring(0, k), -1),
          null,
          MentionChipMode.chip,
        ),
      );
    }
    for (var k = suffix.length; k >= 0; k--) {
      final text = k == 0 ? base : spaced + suffix.substring(0, k - 1);
      push(
        deleteAt + (suffix.length - k) * deleteGap,
        MentionStep(_chipDoc(text, -1), null, MentionChipMode.chip),
      );
    }
    push(
      selectAt,
      MentionStep(_chipDoc(base, 0), null, MentionChipMode.selected),
    );
    push(
      breakAt,
      MentionStep(
        MentionDoc(base, const [], -1),
        null,
        MentionChipMode.breaking,
      ),
    );
    final n = base.length;
    for (var k = 1; k <= n; k++) {
      final u = k / n;
      final at =
          clearAt +
          (clearEnd - clearAt) * (1 - math.pow(1 - u, 1.6).toDouble());
      push(
        at,
        MentionStep(
          MentionDoc(base.substring(0, n - k), const [], -1),
          null,
          MentionChipMode.none,
        ),
      );
    }
    return (steps, times);
  }

  // Popover rows per step: slot (kept while hidden) and visibility.
  static final _tables = _buildTables();

  static (List<List<double>>, List<List<double>>, List<double>, List<double>)
  _buildTables() {
    final lists = [
      for (final s in script)
        s.query == null ? <int>[] : MentionData.rank(s.query!),
    ];
    var lastOpen = <int>[];
    final held = <List<int>>[];
    for (final l in lists) {
      if (l.isNotEmpty) lastOpen = l;
      held.add(l.isEmpty ? lastOpen : l);
    }
    final yAll = <List<double>>[], aAll = <List<double>>[];
    for (var i = 0; i < MentionData.people.length; i++) {
      final known = [for (final h in held) h.indexOf(i)];
      final ys = [...known];
      for (var k = 0; k < ys.length; k++) {
        if (known[k] >= 0) continue;
        var fill = -1;
        for (var j = k - 1; j >= 0 && fill < 0; j--) {
          if (known[j] >= 0) fill = known[j];
        }
        for (var j = k + 1; j < ys.length && fill < 0; j++) {
          if (known[j] >= 0) fill = known[j];
        }
        ys[k] = fill < 0 ? 0 : fill;
      }
      yAll.add([for (final y in ys) y.toDouble()]);
      aAll.add([for (final l in lists) l.contains(i) ? 1.0 : 0.0]);
    }
    return (
      yAll,
      aAll,
      [for (final h in held) h.length.toDouble()],
      [for (final s in script) s.doc.text.isEmpty ? 0.0 : 1.0],
    );
  }

  // MARK: curves

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double easeOutCubic(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOutCubic(double x) =>
      x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double easeOutBack(double x) {
    const c = 1.5;
    final u = x - 1;
    return 1 + (c + 1) * u * u * u + c * u * u;
  }

  static double _superpose(List<double> values, double t, double len) {
    var v = values[0];
    for (var j = 1; j < values.length; j++) {
      final d = values[j] - values[j - 1];
      if (d == 0) continue;
      v += d * easeOutCubic(seg(t, times[j], times[j] + len));
    }
    return v;
  }

  /// Spring-like settle for row slots: a little overshoot, as the person's springs have.
  static double _superposeSpring(List<double> values, double t, double len) {
    var v = values[0];
    for (var j = 1; j < values.length; j++) {
      final d = values[j] - values[j - 1];
      if (d == 0) continue;
      v += d * easeOutBack(seg(t, times[j], times[j] + len));
    }
    return v;
  }

  static int stepAt(double t) {
    var k = 0;
    for (var j = 1; j < times.length; j++) {
      if (t >= times[j]) k = j;
    }
    return k;
  }

  /// Everything that moves between the script's steps, at loop time [t], written into [p].
  static MentionPose pose(double t, [MentionPose? into]) {
    final p = into ?? MentionPose();
    final k = stepAt(t);
    final (ty, ta, counts, text) = _tables;
    for (var i = 0; i < MentionData.people.length; i++) {
      p.rowY[i] = _superposeSpring(ty[i], t, rowMove);
      p.rowA[i] = _superpose(ta[i], t, rowMove * 0.7);
    }
    final open = easeOutBack(seg(t, atAt, atAt + 0.36));
    final close = easeInOutCubic(seg(t, chipAt, chipAt + 0.25));
    final lastKey = times[k] > 0 ? times[k] : 0.0;
    final since = t - lastKey;
    final blink = since < 0.5
        ? 1.0
        : clamp01(0.5 + 1.6 * math.cos(2 * math.pi * (since - 0.5) / 1.06));
    p.focus =
        easeOutCubic(seg(t, focusAt, focusAt + 0.2)) *
        (1 - seg(t, blurAt, blurAt + 0.25));
    p.caret =
        seg(t, focusAt + 0.15, focusAt + 0.25) *
        (1 - seg(t, blurAt - 0.05, blurAt)) *
        blink;
    p.placeholder = 1 - _superpose(text, t, 0.12);
    p.send = _superpose(text, t, 0.2);
    p.pop = t < chipAt ? open : 1 - close;
    p.count = _superpose(counts, t, rowMove);
    p.morph = t < chipAt + morphLen + 0.6
        ? seg(t, chipAt, chipAt + morphLen)
        : 1;
    p.select = easeOutCubic(seg(t, selectAt, selectAt + selectLen));
    p.breakUp = seg(t, breakAt, breakAt + breakLen);
    return p;
  }

  /// The ghost finger: taps the composer, then Maya's row.
  static MentionDot dot(double t, [MentionDot? into]) {
    final d = (into ?? MentionDot())
      ..target = 0
      ..alpha = 0
      ..scale = 1;
    const ats = [fieldTap, pickAt];
    for (var k = 0; k < 2; k++) {
      final at = ats[k];
      final a =
          seg(t, at - 0.24, at - 0.06) * (1 - seg(t, at + 0.12, at + 0.36));
      if (a > d.alpha) {
        d.alpha = a;
        d.target = k;
        d.scale = 1 - 0.22 * math.sin(math.pi * seg(t, at - 0.06, at + 0.16));
      }
    }
    return d;
  }
}

/// A number a person drives: set at once, eased over a duration, or sprung. Sampled against the
/// block's clock, so nothing is written per frame.
class MentionValue {
  MentionValue(double v) : _from = v, _to = v;

  double _from, _to, _start = 0, _duration = 0;
  double Function(double)? _curve;
  double _omega = 0, _zeta = 1, _v0 = 0;
  bool _spring = false;

  void set(double v) {
    _from = v;
    _to = v;
    _duration = 0;
  }

  double value(double now) {
    if (_duration <= 0) return _to;
    final e = now - _start;
    if (e <= 0) return _from;
    if (e >= _duration) return _to;
    if (!_spring)
      return _from + (_to - _from) * (_curve ?? (x) => x)(e / _duration);
    final x0 = _from - _to, w = _omega, z = _zeta;
    if (z < 1) {
      final wd = w * math.sqrt(1 - z * z);
      return _to +
          math.exp(-z * w * e) *
              (x0 * math.cos(wd * e) +
                  (_v0 + z * w * x0) / wd * math.sin(wd * e));
    }
    return _to + (x0 + (_v0 + w * x0) * e) * math.exp(-w * e);
  }

  bool isMoving(double now) => _duration > 0 && now < _start + _duration;

  void timing(
    double target,
    double dur, {
    required double now,
    double Function(double)? curve,
  }) {
    if (dur <= 0) return set(target);
    _from = value(now);
    _to = target;
    _start = now;
    _duration = dur;
    _spring = false;
    _curve = curve;
  }

  /// A spring that settles in about [dur] seconds with the given damping ratio.
  void spring(
    double target,
    double dur, {
    required double damping,
    required double now,
  }) {
    if (dur <= 0) return set(target);
    final v0 = (value(now + 0.004) - value(now)) / 0.004;
    _from = value(now);
    _to = target;
    _start = now;
    _duration = dur * 2.2;
    _spring = true;
    _omega = 2 * math.pi / dur;
    _zeta = damping;
    _v0 = v0;
  }
}
