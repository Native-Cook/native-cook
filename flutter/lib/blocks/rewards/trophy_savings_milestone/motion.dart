import 'dart:math' as math;
import 'dart:typed_data';

/// TrophySavingsMilestoneMotion: the paper streamer's pose. Pose 0 -> 1 feeds the streamer around
/// the cup; 1 -> 2 releases it to the right. The loop is a pure function of time.
abstract final class TsmMotion {
  static const loop = 5.0;
  static const peakHold = 0.22;

  static double clamp(double x, [double low = 0, double high = 1]) =>
      math.min(high, math.max(low, x));
  static double smooth(double x) {
    final u = clamp(x);
    return u * u * u * (10 - 15 * u + 6 * u * u);
  }

  static double openDuration(double p) => math.max(0.08, 0.58 * (1 - clamp(p)));
  static double closeDuration(double p) => 0.18 + 0.30 * clamp(p);
  static double closeProgress(double p0, double age, [double velocity = 0]) {
    final p = clamp(p0), duration = closeDuration(p);
    if (age >= duration) return 0;
    final u = clamp(age / duration), v = clamp(velocity, -3 * p / duration, 0);
    return (2 * u * u * u - 3 * u * u + 1) * p +
        (u * u * u - 2 * u * u + u) * duration * v;
  }

  static double _wrap(double time) => (time % loop + loop) % loop;

  static double loopProgress(double time) {
    final t = _wrap(time);
    if (t < 0.6) return 0;
    if (t < 1.7) return smooth((t - 0.6) / 1.1);
    if (t < 2.6) return 1;
    if (t < 4.4) return 1 - smooth((t - 2.6) / 1.8);
    return 0;
  }

  static double loopPose(double time) {
    final t = _wrap(time);
    final p = loopProgress(t);
    return t < 2.6 ? p : 2 - p;
  }
}

enum TsmMode { idle, loop, drag, event, waiting, paused }

/// The controller's motion record (TrophySavingsMilestoneMotion's stored fields).
class TsmState {
  TsmMode mode = TsmMode.idle;
  int generation = 0;
  double progress = 0, pose = 0, epoch = 0, direction = 0;
  double contactOrigin = 0,
      contactPoseOrigin = 0,
      contactDirection = 0,
      contactVelocity = 0;
  double translationOrigin = 0,
      eventOrigin = 0,
      eventPoseOrigin = 0,
      eventStarted = 0;
  bool eventDemo = false, eventUserPeak = false;

  void clear() {
    mode = TsmMode.idle;
    progress = pose = epoch = direction = 0;
    contactOrigin = contactPoseOrigin = contactDirection = contactVelocity = 0;
    translationOrigin = eventOrigin = eventPoseOrigin = eventStarted = 0;
    eventDemo = eventUserPeak = false;
  }

  double presentedPose(double now) {
    if (mode == TsmMode.loop) return TsmMotion.loopPose(now - epoch);
    if (mode != TsmMode.event) return pose;
    final age = math.max(0.0, now - eventStarted);
    if (eventDemo) {
      final opening = TsmMotion.openDuration(eventOrigin);
      if (age < opening)
        return eventPoseOrigin +
            (1 - eventPoseOrigin) * TsmMotion.smooth(age / opening);
      if (age < opening + TsmMotion.peakHold) return 1;
      return 2 - TsmMotion.closeProgress(1, age - opening - TsmMotion.peakHold);
    }
    final p = TsmMotion.closeProgress(eventOrigin, age, contactVelocity);
    return eventPoseOrigin >= 1 ? 2 - p : p;
  }

  double get peakTime => eventDemo ? TsmMotion.openDuration(eventOrigin) : 0;
  double get endTime => eventDemo
      ? peakTime + TsmMotion.peakHold + TsmMotion.closeDuration(1)
      : TsmMotion.closeDuration(eventOrigin);

  void begin(
    double p0, {
    required bool demo,
    required bool userPeak,
    required double now,
    double velocity = 0,
  }) {
    final oldPose = presentedPose(now), p = TsmMotion.clamp(p0);
    pose = p <= 0.000001 && oldPose >= 1.999999 ? 0 : oldPose;
    mode = TsmMode.event;
    generation += 1;
    progress = p;
    eventOrigin = p;
    eventPoseOrigin = pose;
    eventStarted = now;
    eventDemo = demo;
    contactVelocity = demo ? 0 : velocity;
    eventUserPeak = userPeak && (demo || p >= 0.985);
  }
}

/// TrophySavingsMilestoneCelebration: when each confetti piece woke and when the paper touched the cup.
class TsmScene {
  double clock = 0, progress = 0, contactStart = -1, cadence = 1;
  final wakeStarts = Float64List(18)..fillRange(0, 18, -1);
  int generation = 0;
  bool reduced = false, active = false;

  static const settle = 0.96;
  static const thresholds = [
    0.12,
    0.23,
    0.08,
    0.18,
    0.76,
    0.91,
    0.28,
    0.4,
    0.2,
    0.62,
    0.74,
    0.54,
    0.11,
    0.83,
    0.04,
    0.84,
    0.29,
    0.16, //
  ];
  static final galleryStarts = [
    for (final threshold in thresholds)
      () {
        var low = 0.6, high = 1.7;
        for (var i = 0; i < 15; i++) {
          final mid = (low + high) * 0.5;
          if (TsmMotion.loopProgress(mid) < threshold) {
            low = mid;
          } else {
            high = mid;
          }
        }
        return (low + high) * 0.5;
      }(),
  ];

  void reset() {
    clock = progress = 0;
    contactStart = -1;
    cadence = 1;
    wakeStarts.fillRange(0, 18, -1);
    generation = 0;
    reduced = active = false;
  }

  void copyFrom(TsmScene o) {
    clock = o.clock;
    progress = o.progress;
    contactStart = o.contactStart;
    cadence = o.cadence;
    wakeStarts.setAll(0, o.wakeStarts);
    generation = o.generation;
    reduced = o.reduced;
    active = o.active;
  }

  /// The loop's scene at [time].
  void gallery(double time, [int generation = 0]) {
    final t = (time % TsmMotion.loop + TsmMotion.loop) % TsmMotion.loop;
    clock = t;
    progress = TsmMotion.loopProgress(t);
    for (var i = 0; i < 18; i++) {
      wakeStarts[i] = t >= galleryStarts[i] ? galleryStarts[i] : -1;
    }
    contactStart = t >= 1.53 ? 1.53 : -1;
    this.generation = generation;
    reduced = false;
    active = t >= 0.6 && t < 4.4;
    cadence = 2.4;
  }

  double get _last {
    var last = contactStart;
    for (final w in wakeStarts) {
      if (w > last) last = w;
    }
    return last;
  }

  bool get settled {
    if (!active || reduced) return true;
    if (progress > 0.000001) return false;
    final last = _last;
    return last < 0 || clock >= last + settle * cadence;
  }

  /// The latest moment any piece's effect still plays (for scheduling the end of an event).
  double get lastStart => _last;

  void advance(double clock, double p, int generation) {
    if (p > progress + 0.000001) {
      for (var i = 0; i < 18; i++) {
        if (wakeStarts[i] < 0 && p >= thresholds[i]) wakeStarts[i] = clock;
      }
      if (contactStart < 0 && p >= 0.88) contactStart = clock;
    }
    this.clock = clock;
    progress = p;
    this.generation = generation;
    active = true;
    reduced = false;
  }
}

/// The cached arc-length guides of the streamer (paper-guides.json as little-endian floats): the feed
/// around the cup and 17 release shapes, each point (distance, centre x, y, tangent x, y, facing).
class TsmGuides {
  TsmGuides(ByteData bytes)
    : data = bytes.buffer.asFloat32List(
        bytes.offsetInBytes,
        bytes.lengthInBytes ~/ 4,
      ) {
    final n = data[0].round();
    var offset = 1 + n * 8;
    for (var g = 0; g < n; g++) {
      final h = 1 + g * 8;
      final count = data[h].round();
      starts.add(offset);
      counts.add(count);
      seams.add(data[h + 1]);
      lengths.add(data[h + 2]);
      feedLengths.add(data[h + 3]);
      final nb = data[h + 4].round();
      boundaries.add([for (var i = 0; i < nb; i++) data[h + 5 + i].toDouble()]);
      offset += count * 6;
    }
  }

  final Float32List data;
  final starts = <int>[], counts = <int>[];
  final seams = <double>[], lengths = <double>[], feedLengths = <double>[];
  final boundaries = <List<double>>[];

  double distance(int g, int i) => data[starts[g] + i * 6];
  double cx(int g, int i) => data[starts[g] + i * 6 + 1];
  double cy(int g, int i) => data[starts[g] + i * 6 + 2];
  double tx(int g, int i) => data[starts[g] + i * 6 + 3];
  double ty(int g, int i) => data[starts[g] + i * 6 + 4];
  double facing(int g, int i) => data[starts[g] + i * 6 + 5];
}

/// TrophySavingsMilestoneStreamerGeometry.frame, written into preallocated buffers.
class TsmStreamer {
  TsmStreamer(this.guides);

  final TsmGuides guides;
  static const feedJointX = 35.24, feedJointY = 154.95;
  static const maxStations = 64;

  double headDistance = 0,
      tailDistance = 0,
      bodyLength = 0,
      tipLength = 0,
      coiledLength = 0;
  double coilScale = 1,
      coilJointX = feedJointX,
      coilJointY = feedJointY,
      coilWidth = 0,
      coilOpacity = 0;
  double meshOpacity = 0;
  double rollX = 0,
      rollY = 0,
      rollTx = 1,
      rollTy = 0,
      rollWidth = 0,
      rollOpacity = 0;
  bool rollForeground = false;

  /// Stations at each distance: centre, tangent, width, facing, join blend.
  int stations = 0;
  final sx = Float64List(maxStations), sy = Float64List(maxStations);
  final stx = Float64List(maxStations), sty = Float64List(maxStations);
  final sw = Float64List(maxStations),
      sf = Float64List(maxStations),
      sj = Float64List(maxStations);

  /// Span i joins station i and i + 1; [spanForeground] its layer, [spanLive] false for a zero span.
  final spanForeground = List<bool>.filled(maxStations, false);
  final spanLive = List<bool>.filled(maxStations, false);
  final _distances = Float64List(maxStations);

  static double _smooth(double x) => TsmMotion.smooth(x);
  static double _clamp(double x, [double a = 0, double b = 1]) =>
      math.min(b, math.max(a, x));
  static double _lerp(double a, double b, double q) => a + (b - a) * q;

  int _ga = 0, _gb = 0;
  double _m = 0;

  void _pair(double release) {
    if (release < 0) {
      _ga = _gb = 0;
      _m = 0;
      return;
    }
    final q = _clamp(release) * 16;
    final low = math.min(15, q.floor());
    _ga = 1 + low;
    _gb = 2 + low;
    _m = q - low;
  }

  static bool _layer(int curve, double t, double release) {
    if (curve == 4) return release < 0.19;
    if (curve == 5) return true;
    return curve == 6 || (curve == 7 && t < 0.5);
  }

  // The last sample.
  double _px = 0, _py = 0, _ptx = 0, _pty = 0, _pf = 0;
  bool _pfg = false;

  void _sample(double distance, double release) {
    final g = guides, ga = _ga, gb = _gb, m = _m;
    final d = _clamp(distance, 0, _lerp(g.lengths[ga], g.lengths[gb], m));
    var low = 0, high = g.counts[ga] - 1;
    while (low + 1 < high) {
      final mid = (low + high) ~/ 2;
      if (_lerp(g.distance(ga, mid), g.distance(gb, mid), m) <= d) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final da = _lerp(g.distance(ga, low), g.distance(gb, low), m);
    final db = _lerp(g.distance(ga, high), g.distance(gb, high), m);
    final q = (d - da) / math.max(0.000001, db - da);
    _pfg = release < 0
        ? d >= g.seams[0]
        : _layer(((low + 0.001) / 64).floor(), ((low + q) % 64) / 64, release);
    _px = _mix2(
      m,
      q,
      g.cx(ga, low),
      g.cx(gb, low),
      g.cx(ga, high),
      g.cx(gb, high),
    );
    _py = _mix2(
      m,
      q,
      g.cy(ga, low),
      g.cy(gb, low),
      g.cy(ga, high),
      g.cy(gb, high),
    );
    final tx = _mix2(
      m,
      q,
      g.tx(ga, low),
      g.tx(gb, low),
      g.tx(ga, high),
      g.tx(gb, high),
    );
    final ty = _mix2(
      m,
      q,
      g.ty(ga, low),
      g.ty(gb, low),
      g.ty(ga, high),
      g.ty(gb, high),
    );
    final len = math.max(0.000001, math.sqrt(tx * tx + ty * ty));
    _ptx = tx / len;
    _pty = ty / len;
    _pf = _mix2(
      m,
      q,
      g.facing(ga, low),
      g.facing(gb, low),
      g.facing(ga, high),
      g.facing(gb, high),
    );
  }

  static double _mix2(
    double m,
    double q,
    double a0,
    double a1,
    double b0,
    double b1,
  ) => _lerp(_lerp(a0, a1, m), _lerp(b0, b1, m), q);

  double _stationWidth(double d, double opening) {
    final projected = 0.8 + 33.2 * _pf.abs() * opening;
    return 1.3 + (projected - 1.3) * _smooth(d / 22);
  }

  void frame(double progress, double pose) {
    final g = guides;
    final release = pose >= 1 ? _clamp(pose - 1) : -1.0;
    _pair(release);
    final a = _ga, b = _gb, m = _m;
    final feed = _lerp(g.feedLengths[a], g.feedLengths[b], m),
        total = _lerp(g.lengths[a], g.lengths[b], m);
    final turnEnd = release < 0
        ? feed
        : _lerp(g.distance(a, 7 * 64), g.distance(b, 7 * 64), m);
    final gather = release < 0 ? 0.0 : _smooth((release - 0.78) / 0.22);
    final head = release < 0
        ? _clamp(progress) * g.lengths[0]
        : feed +
              (turnEnd - feed) * _smooth(release / 0.5) +
              (total - turnEnd) * gather;
    final tip = 36 * _smooth((head - 45) / 65) * (1 - gather);
    final body = release < 0 ? math.min(head, 250 - tip) : 214 * (1 - gather);
    final tail = math.max(0.0, head - body),
        coiled = math.max(0.0, 250 - body - tip);
    final opening = _smooth((head - 24) / 50) * (1 - 0.96 * gather);
    stations = 0;
    if (body > 0.000001) {
      var n = 0;
      _distances[n++] = tail;
      final steps = math.max(1, (body / 6.5).ceil());
      for (var i = 1; i < steps; i++) {
        _distances[n++] = tail + body * i / steps;
      }
      final ba = g.boundaries[a], bb = g.boundaries[b];
      for (var i = 0; i < ba.length; i++) {
        final d = _lerp(ba[i], bb[i], m);
        if (d > tail && d < head) _distances[n++] = d;
      }
      _distances[n++] = head;
      // Insertion sort: a handful of boundaries among sorted steps.
      for (var i = 1; i < n; i++) {
        final v = _distances[i];
        var j = i - 1;
        while (j >= 0 && _distances[j] > v) {
          _distances[j + 1] = _distances[j];
          j--;
        }
        _distances[j + 1] = v;
      }
      for (var i = 0; i < n; i++) {
        final d = _distances[i];
        _sample(d, release);
        sx[i] = _px;
        sy[i] = _py;
        stx[i] = _ptx;
        sty[i] = _pty;
        sf[i] = _pf;
        sw[i] = _stationWidth(d, opening);
        sj[i] = _smooth((d - head + 22) / 22) * _smooth((head - 45) / 65);
      }
      for (var i = 1; i < n; i++) {
        final x = _distances[i - 1], y = _distances[i];
        spanLive[i - 1] = y - x > 0.000001;
        if (spanLive[i - 1]) {
          _sample((x + y) * 0.5, release);
          spanForeground[i - 1] = _pfg;
        }
      }
      stations = n;
    }
    _sample(head, release);
    final hx = _px, hy = _py, htx = _ptx, hty = _pty, hfg = _pfg;
    final width = _stationWidth(head, opening);
    final radius = math.sqrt(1.6 * 1.6 + 0.45 * coiled / math.pi);
    final full = math.sqrt(1.6 * 1.6 + 0.45 * 250 / math.pi);
    headDistance = head;
    tailDistance = tail;
    bodyLength = body;
    tipLength = tip;
    coiledLength = coiled;
    coilScale = radius / full;
    coilJointX = release < 0 ? feedJointX : hx;
    coilJointY = release < 0 ? feedJointY : hy;
    coilWidth = 1.3 + 0.8 * math.sin(math.pi * (1 - coiled / 250));
    coilOpacity =
        0.75 *
        (release < 0 ? _smooth(coiled / 10) : _smooth((gather - 0.72) / 0.28));
    meshOpacity = _smooth(head / 8);
    rollX = hx;
    rollY = hy;
    rollTx = htx;
    rollTy = hty;
    rollWidth = width;
    rollOpacity = _smooth(tip / 36) * (1 - _smooth((gather - 0.58) / 0.24));
    rollForeground = hfg;
  }
}
