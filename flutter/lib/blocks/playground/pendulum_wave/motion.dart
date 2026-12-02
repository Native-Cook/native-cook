import 'dart:math' as math;
import 'dart:typed_data';

/// Swift `PendulumWaveTuning`: fifteen pendulums tuned so that in one [cycle] the longest swings
/// [baseSwings] times and each shorter one once more than its neighbour.
///
/// World units: the table is y = 0, y is up, the row runs along z, the bobs swing along x.
abstract final class PendulumWaveTuning {
  /// Seconds the autoplay script takes before it starts over.
  static const double loop = 36;
  static const int count = 15;
  static const double cycle = 30;
  static const double baseSwings = 24;
  static const double beamY = 12;
  static const double longest = 10;
  static const double spacing = 1;
  static const double vHalf = .42;
  static const double bobR = .36;
  static const double amplitudeMax = 2;
  static const double give = .6;
  static const double gripK = 520;
  static const double gripDamp = 41;
  static const double substep = 1 / 240;
  static const double maxFrame = 1 / 30;
  static const int trail = 24;
  static const double trailStep = 1 / 60;
  static const double combIn = .22;
  static const double combOut = .35;

  static const int eventGrab = 1;
  static const int eventRelease = 2;

  static const int viewThreeQuarter = 0;
  static const int viewTop = 1;
  static const int viewSide = 2;
  static const viewNames = ['3/4', 'Top', 'Side'];
  static const views = [
    PendulumWaveCamera(36, 20, 34),
    PendulumWaveCamera(0, 76, 29),
    PendulumWaveCamera(20, 6, 31),
  ];
  static const double orbit = 16;
  static const double morph = 1.5;

  static const double amplitude = 1.7;
  static const double grabAt = .6;
  static const double pulledAt = 2.2;
  static const double releaseAt = 2.4;
  static const double catchAt = releaseAt + cycle;
  static const double homeAt = catchAt + 2.1;
  static const double setDownAt = homeAt + .4;
  static const viewScript = [
    (9.5, viewTop),
    (17.5, viewSide),
    (25.5, viewThreeQuarter),
  ];

  static double rowZ(int k) => (k - (count - 1) / 2) * spacing;

  /// A sideways offset limited to [amplitudeMax] with a soft give.
  static double rubber(double x) {
    final a = x.abs();
    if (a <= amplitudeMax) return x;
    final sign = x > 0 ? 1.0 : -1.0;
    return sign *
        (amplitudeMax + give * (1 - math.exp(-(a - amplitudeMax) / give)));
  }

  static double easeInOut(double p) {
    final t = math.min(1.0, math.max(0.0, p));
    return t < .5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;
  }

  static PendulumWaveCamera viewCamera(int index, double t) {
    final v = views[index];
    final sway = index == viewThreeQuarter
        ? orbit * math.sin(2 * math.pi * t / loop)
        : 0.0;
    return PendulumWaveCamera(v.yaw + sway, v.pitch, v.dist);
  }

  static PendulumWaveCamera blendCamera(
    PendulumWaveCamera a,
    PendulumWaveCamera b,
    double p,
  ) {
    final e = easeInOut(p);
    final lift = math.sin(math.pi * e) * 3;
    return PendulumWaveCamera(
      a.yaw + (b.yaw - a.yaw) * e,
      a.pitch + (b.pitch - a.pitch) * e,
      a.dist + (b.dist - a.dist) * e + lift,
    );
  }

  /// True when the loop's clock went past [at] between [before] and [now] (wrapping).
  static bool passed(double before, double now, double at) =>
      now >= before ? before < at && now >= at : at > before || at <= now;
}

/// An orbit round the scene's middle: yaw and pitch in degrees, distance in world units.
class PendulumWaveCamera {
  const PendulumWaveCamera(this.yaw, this.pitch, this.dist);
  final double yaw, pitch, dist;
}

typedef _T = PendulumWaveTuning;

/// Swift `PendulumWaveSim`: free pendulums advanced exactly as harmonic oscillators, a comb that
/// pulls them with a stiff spring in 1/240 s substeps, and a light trail per bob.
class PendulumWaveSim {
  PendulumWaveSim() {
    for (var k = 0; k < _T.count; k++) {
      final swings = _T.baseSwings + k;
      w[k] = 2 * math.pi * swings / _T.cycle;
      final r = _T.baseSwings / swings;
      length[k] = _T.longest * r * r;
    }
  }

  final x = Float64List(_T.count);
  final v = Float64List(_T.count);
  final w = Float64List(_T.count);
  final length = Float64List(_T.count);

  /// Trail ring buffer: [_T.trail] past x per pendulum at `k * trail + i`, newest at [trailHead].
  final trail = Float64List(_T.count * _T.trail);
  int trailHead = 0;
  double trailClock = 0;
  bool held = false;
  double combX = 0;
  double combShown = 0;

  /// Seconds since the last release, for the cycle readout (-1 before the first).
  double sinceRelease = -1;
  double time = 0;
  int events = 0;
  bool eventsByUser = false;

  void grab(double at, {required bool byUser}) {
    held = true;
    combX = at;
    events |= _T.eventGrab;
    if (byUser) eventsByUser = true;
  }

  void move(double to) {
    if (held) combX = _T.rubber(to);
  }

  void release({required bool byUser, required bool timed}) {
    if (!held) return;
    held = false;
    sinceRelease = timed ? 0 : -1;
    events |= _T.eventRelease;
    if (byUser) eventsByUser = true;
  }

  void step(double frame) {
    final dt = math.min(frame, _T.maxFrame);
    time += dt;
    if (sinceRelease >= 0 && !held) sinceRelease += dt;
    if (held) {
      combShown = math.min(1, combShown + dt / _T.combIn);
      final n = math.max(1, (dt / _T.substep - 1e-6).ceil());
      final h = dt / n;
      for (var i = 0; i < n; i++) {
        for (var k = 0; k < _T.count; k++) {
          final a = _T.gripK * (combX - x[k]) - _T.gripDamp * v[k];
          v[k] += a * h;
          x[k] += v[k] * h;
        }
      }
    } else {
      combShown = math.max(0, combShown - dt / _T.combOut);
      for (var k = 0; k < _T.count; k++) {
        final wk = w[k];
        final c = math.cos(wk * dt), sn = math.sin(wk * dt);
        final xk = x[k], u = v[k] / wk;
        x[k] = xk * c + u * sn;
        v[k] = (u * c - xk * sn) * wk;
      }
    }
    trailClock += dt;
    while (trailClock >= _T.trailStep) {
      trailClock -= _T.trailStep;
      trailHead = (trailHead + 1) % _T.trail;
      for (var k = 0; k < _T.count; k++) {
        trail[k * _T.trail + trailHead] = x[k];
      }
    }
  }

  /// The bob of pendulum [k] at sideways offset [at]: its sideways offset (clamped) and height.
  double bobX(int k, double at) {
    final l = length[k];
    return math.max(-l * .95, math.min(l * .95, at));
  }

  double bobY(int k, double at) {
    final l = length[k], off = bobX(k, at);
    return _T.beamY - math.sqrt(l * l - off * off);
  }

  /// Drives the comb from the loop's clock; returns the view the script wants now.
  int script(double before, double now) {
    if (_T.passed(before, now, _T.grabAt)) grab(0, byUser: false);
    if (now >= _T.grabAt && now < _T.releaseAt && held) {
      move(
        _T.amplitude *
            _T.easeInOut((now - _T.grabAt) / (_T.pulledAt - _T.grabAt)),
      );
    }
    if (_T.passed(before, now, _T.releaseAt)) {
      release(byUser: false, timed: true);
    }
    if (_T.passed(before, now, _T.catchAt)) {
      grab(_T.amplitude, byUser: false);
      sinceRelease = -1;
    }
    if (now >= _T.catchAt && held) {
      move(
        _T.amplitude *
            (1 - _T.easeInOut((now - _T.catchAt) / (_T.homeAt - _T.catchAt))),
      );
    }
    if (_T.passed(before, now, _T.setDownAt)) {
      release(byUser: false, timed: false);
    }
    var view = _T.viewThreeQuarter;
    for (final (at, index) in _T.viewScript) {
      if (now >= at) view = index;
    }
    return view;
  }

  /// Whether anything still moves (a swing, the comb fading).
  bool get busy {
    if (held || combShown > 0) return true;
    for (var k = 0; k < _T.count; k++) {
      if (x[k].abs() > 1e-4 || v[k].abs() > 1e-4) return true;
    }
    return false;
  }
}

/// The camera on the screen: centre, focal length, position and its right, up and forward axes.
class PendulumWaveView {
  /// What the camera looks at.
  static const double targetY = 6.2;

  double cx = 0, cy = 0, f = 1;
  double cX = 0, cY = 0, cZ = 0;
  double rX = 0, rY = 0, rZ = 0;
  double uX = 0, uY = 0, uZ = 0;
  double wX = 0, wY = 0, wZ = 0;

  /// The last [project]ion: screen x, y and depth.
  double px = 0, py = 0, pz = 0;

  void set(
    PendulumWaveCamera cam, {
    required double width,
    required double focal,
    required double centreY,
  }) {
    final yaw = cam.yaw * math.pi / 180, pitch = cam.pitch * math.pi / 180;
    cX = cam.dist * math.cos(pitch) * math.sin(yaw);
    cY = targetY + cam.dist * math.sin(pitch);
    cZ = cam.dist * math.cos(pitch) * math.cos(yaw);
    var l = math.sqrt(cX * cX + (targetY - cY) * (targetY - cY) + cZ * cZ);
    wX = -cX / l;
    wY = (targetY - cY) / l;
    wZ = -cZ / l;
    l = math.sqrt(wZ * wZ + wX * wX);
    rX = -wZ / l;
    rY = 0;
    rZ = wX / l;
    uX = rY * wZ - rZ * wY;
    uY = rZ * wX - rX * wZ;
    uZ = rX * wY - rY * wX;
    cx = width / 2;
    cy = centreY;
    f = focal;
  }

  /// World point to screen, into [px], [py], [pz].
  void project(double x, double y, double z) {
    final dx = x - cX, dy = y - cY, dz = z - cZ;
    final depth = math.max(.1, dx * wX + dy * wY + dz * wZ);
    final sx = dx * rX + dy * rY + dz * rZ;
    final sy = dx * uX + dy * uY + dz * uZ;
    px = cx + f * sx / depth;
    py = cy - f * sy / depth;
    pz = depth;
  }
}

/// Swift `PendulumWaveEngine` without UIKit: the pendulums, the script's clock and the camera,
/// stepped once a frame; haptics and view changes are queued for the widget.
class PendulumWaveEngine {
  final sim = PendulumWaveSim();
  double clock = 0;
  double hold = 0;
  bool? _wasAuto;
  bool reduced = false;
  PendulumWaveCamera _camFrom = _T.viewCamera(_T.viewThreeQuarter, 0);
  int viewTo = _T.viewThreeQuarter;
  double morph = 1;
  double orbit = 0;
  double _axisX = 1, _axisY = 0;
  double _dragFrom = 0;
  bool dragging = false;
  bool _touching = false;
  final _probe = PendulumWaveView();

  /// Haptics since the last drain: 1 grab (soft), 2 release (light), 3 view (selection).
  final haptics = <int>[];

  /// Whether the widget's view label needs to change.
  bool viewChanged = false;

  /// Whether [configure] has seen the autoplay flag yet.
  bool get configured => _wasAuto != null;

  PendulumWaveCamera get camera {
    final target = _T.viewCamera(viewTo, orbit);
    return morph < 1 ? _T.blendCamera(_camFrom, target, morph) : target;
  }

  void setView(int index, {required bool byUser}) {
    if (index == viewTo) return;
    _camFrom = camera;
    viewTo = index;
    morph = reduced ? 1 : 0;
    viewChanged = true;
    if (byUser) haptics.add(3);
  }

  /// Takes the settings of this frame (the autoplay flag resets the script when it changes).
  void configure({required bool auto, required bool reduced}) {
    this.reduced = reduced;
    if (_wasAuto != auto) {
      _wasAuto = auto;
      clock = 0;
      orbit = 0;
      hold = 0;
    }
  }

  /// One frame of [frame] seconds (capped at 1/30 s like the source).
  void step(
    double frame, {
    required bool auto,
    required double width,
    required double focal,
    required double centreY,
  }) {
    final dt = math.min(math.max(frame, 0.0), _T.maxFrame);
    if (dt > 0) {
      if (dragging) hold = 4;
      if (hold > 0) {
        hold -= dt;
        if (hold <= 0) {
          clock = 0;
          orbit = 0;
        }
      } else if (auto) {
        final before = clock;
        final now = (before + dt) % _T.loop;
        clock = now;
        setView(sim.script(before, now), byUser: false);
      }
      if (!reduced) orbit = (orbit + dt) % _T.loop;
      if (morph < 1) morph = math.min(1, morph + dt / _T.morph);
      sim.step(dt);
      if (sim.events != 0) {
        if (sim.eventsByUser) {
          if (sim.events & _T.eventRelease != 0) {
            haptics.add(2);
          } else if (sim.events & _T.eventGrab != 0) {
            haptics.add(1);
          }
        }
        sim.events = 0;
        sim.eventsByUser = false;
      }
    }
    if (width > 0) {
      _probe.set(camera, width: width, focal: focal, centreY: centreY);
      _probe.project(0, 6, 0);
      final ax = _probe.px, ay = _probe.py;
      _probe.project(1, 6, 0);
      _axisX = _probe.px - ax;
      _axisY = _probe.py - ay;
    }
  }

  /// Whether the next frame changes anything.
  bool get busy => morph < 1 || hold > 0 || dragging || _touching || sim.busy;

  /// A finger moved: [dx], [dy] is the travel since it went down.
  void touchMoved(double dx, double dy) {
    _touching = true;
    if (!dragging) {
      if (dx.abs() <= 10) return;
      hold = 4;
      var mean = 0.0;
      for (var k = 0; k < _T.count; k++) {
        mean += sim.x[k] / _T.count;
      }
      _dragFrom = mean;
      dragging = true;
      sim.grab(mean, byUser: true);
    }
    hold = 4;
    final per = _axisX * _axisX + _axisY * _axisY;
    final along = per > 0 ? (dx * _axisX + dy * _axisY) / per : 0.0;
    sim.move(_dragFrom + along);
  }

  void touchDown() => _touching = true;

  /// The finger lifted after [held] seconds: a drag lets go, a short touch is a tap (next view).
  void touchEnded(double held) {
    _touching = false;
    if (dragging) {
      sim.release(byUser: true, timed: true);
      dragging = false;
      return;
    }
    if (held <= .35) {
      hold = 4;
      setView((viewTo + 1) % _T.viewNames.length, byUser: true);
    }
  }

  /// The system took the touch.
  void touchCancelled() {
    _touching = false;
    if (dragging) {
      sim.release(byUser: true, timed: true);
      dragging = false;
    }
  }
}
