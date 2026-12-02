import 'dart:math' as math;

// The sign's life: which words are switched on, how bright each tube is, and how the sign swings
// (a port of NeonSignFlickerEngine.swift, step for step). Everything advances on one fixed tick
// from one clock; the "random" in the buzz is a hash of the tube and the time slot, so it is the
// same on every run.

abstract final class NsfTiming {
  static const double tick = 1 / 60;
  static const int maxTicks = 3;

  static const double loop = 12;
  static const double scriptOpenOn = .5;
  static const double scriptGlassOn = 1.45;
  static const double scriptLateOn = 2.15;
  static const double scriptSag = 4.7;
  static const double scriptPush = 5.7;
  static const double scriptLateOff = 8.3;
  static const double scriptLateBack = 8.9;
  static const scriptAllOff = [10.7, 10.85, 11.0];
  static const double scriptSettle = 9.5;
  static const double scriptPushSpeed = .55;

  static const double letterStep = .16;
  static const double letterStepOff = .03;
  static const double ignite = .42;
  static const double buzzRate = 30;
  static const double warmFrom = .58;
  static const double warmTime = .55;
  static const double stutterEvery = 1.6;
  static const double stutterChance = .7;
  static const double stutterLength = .42;
  static const double stutterRate = 22;
  static const double faultyDim = .86;
  static const double sagTime = .75;
  static const double riseRate = 55;
  static const double fallRate = 28;
  static const double calmFade = .45;

  static const double period = 2;
  static const double w0 = 2 * math.pi / period;
  static const double damping = 1;
  static const double dampingSettle = 2.4;

  static const int words = 3;
}

typedef _T = NsfTiming;

/// The simulation state, mutated in place one tick at a time.
class NsfSim {
  NsfSim({
    required this.word,
    required this.order,
    required this.faulty,
    required this.looping,
    required this.reduced,
  }) : level = List<double>.filled(word.length, 0);

  double time = 0, clock = 0, hold = 0;
  bool looping, reduced;
  final on = [0, 0, 0];
  final switchedAt = [-100.0, -100.0, -100.0];
  final List<int> word, order;
  final List<double> level;
  final int faulty;
  double sagAt = -100;
  double theta = 0, omega = 0;
  bool dragging = false;
  final words = [0.0, 0.0, 0.0];
  final _count = [0, 0, 0];

  /// A hash of two integers to [0, 1) with 32-bit wrapping maths (JavaScript's Math.imul).
  static double hash(int a, int b) {
    var h = (_imul(a, 374761393) + _imul(b, 668265263)).toSigned(32);
    h = _imul(h ^ ((h & 0xffffffff) >> 13), 1274126177);
    h ^= (h & 0xffffffff) >> 16;
    return (h & 0xffffffff) / 4294967296;
  }

  static int _imul(int a, int b) {
    final al = a & 0xffff, ah = (a >> 16) & 0xffff;
    return ((al * b) + (((ah * b) & 0xffff) << 16)).toSigned(32);
  }

  bool setWord(int w, int value) {
    if (on[w] == value) return false;
    on[w] = value;
    switchedAt[w] = time;
    return true;
  }

  double _stutter(int i, double age) {
    final episode = (age / _T.stutterEvery).floor();
    if (hash(i * 7 + 3, episode) > _T.stutterChance) return 1;
    final start = .15 + .9 * hash(i * 7 + 5, episode);
    final into = age - episode * _T.stutterEvery - start;
    if (into < 0 || into > _T.stutterLength) return 1;
    return hash(i * 13 + 1, (age * _T.stutterRate).floor()) > .45 ? .95 : .07;
  }

  double _sag(double dt) {
    if (dt < 0 || dt > _T.sagTime) return 1;
    if (dt < .07) return .22;
    if (dt < .15) return .9;
    if (dt < .24) return .12;
    return .5 + .5 * ((dt - .24) / (_T.sagTime - .24));
  }

  double _target(int i) {
    final w = word[i];
    if (on[w] == 0) {
      final age = time - switchedAt[w] - order[i] * _T.letterStepOff;
      if (age < 0) return level[i];
      if (!reduced && age < .06) return .12;
      if (!reduced && age < .11) return .5;
      return 0;
    }
    final age = time - switchedAt[w] - order[i] * _T.letterStep;
    if (age < 0) return 0;
    if (reduced) return math.min(1, age / _T.calmFade);
    double b;
    if (age < _T.ignite) {
      final slot = (age * _T.buzzRate).floor();
      final lit = hash(i * 31 + 17, slot) > .85 - .7 * age / _T.ignite;
      b = lit ? .45 + .35 * hash(i * 31 + 19, slot) : .03;
    } else {
      b =
          _T.warmFrom +
          (1 - _T.warmFrom) * (1 - math.exp(-(age - _T.ignite) / _T.warmTime));
    }
    if (i == faulty && age >= _T.ignite)
      b *= _T.faultyDim * _stutter(i, age - _T.ignite);
    return b * _sag(time - sagAt);
  }

  static bool _crossed(double before, double after, double at) =>
      before < at && after >= at;

  void _script(double before, double after) {
    if (_crossed(before, after, _T.scriptOpenOn)) setWord(0, 1);
    if (_crossed(before, after, _T.scriptGlassOn)) setWord(2, 1);
    if (_crossed(before, after, _T.scriptLateOn)) setWord(1, 1);
    if (_crossed(before, after, _T.scriptSag)) sagAt = time;
    if (_crossed(before, after, _T.scriptPush) && !reduced)
      omega += _T.scriptPushSpeed;
    if (_crossed(before, after, _T.scriptLateOff)) setWord(1, 0);
    if (_crossed(before, after, _T.scriptLateBack)) setWord(1, 1);
    if (_crossed(before, after, _T.scriptAllOff[0])) setWord(2, 0);
    if (_crossed(before, after, _T.scriptAllOff[1])) setWord(0, 0);
    if (_crossed(before, after, _T.scriptAllOff[2])) setWord(1, 0);
  }

  static final double _rise = 1 - math.exp(-_T.riseRate * _T.tick);
  static final double _fall = 1 - math.exp(-_T.fallRate * _T.tick);

  /// One tick: the script, every tube's brightness, then the swing.
  void step() {
    time += _T.tick;
    if (hold > 0) {
      hold -= _T.tick;
      if (hold <= 0) clock = 0;
    } else if (looping) {
      final before = clock;
      var after = before + _T.tick;
      if (after >= _T.loop) {
        _script(before, _T.loop);
        after -= _T.loop;
        _script(-1, after);
      } else {
        _script(before, after);
      }
      clock = after;
    }

    for (var i = 0; i < level.length; i++) {
      final goal = _target(i);
      final l = level[i];
      level[i] = l + (goal - l) * (goal > l ? _rise : _fall);
    }

    if (dragging) return;
    if (reduced) {
      theta = 0;
      omega = 0;
      return;
    }
    final damping = looping && hold <= 0 && clock > _T.scriptSettle
        ? _T.dampingSettle
        : _T.damping;
    final accel = -_T.w0 * _T.w0 * math.sin(theta) - damping * omega;
    omega += accel * _T.tick;
    theta += omega * _T.tick;
  }

  /// Mean brightness of each word's tubes, into [words].
  List<double> wordLevels() {
    for (var w = 0; w < _T.words; w++) {
      words[w] = 0;
      _count[w] = 0;
    }
    for (var i = 0; i < level.length; i++) {
      words[word[i]] += level[i];
      _count[word[i]]++;
    }
    for (var w = 0; w < _T.words; w++) {
      words[w] = _count[w] > 0 ? words[w] / _count[w] : 0;
    }
    return words;
  }
}

/// Drives the simulation from the frame clock: at most [NsfTiming.maxTicks] fixed ticks per
/// frame, the remainder carried (and capped at one tick).
class NsfEngine {
  NsfEngine({
    required List<int> word,
    required List<int> order,
    required int faulty,
    bool looping = false,
    bool reduced = false,
  }) : sim = NsfSim(
         word: word,
         order: order,
         faulty: faulty,
         looping: looping,
         reduced: reduced,
       );

  final NsfSim sim;
  double _acc = 0;
  double _grabTheta = 0, _grabPhi = 0;

  void step(double dt, {required bool looping, required bool reduced}) {
    sim
      ..looping = looping
      ..reduced = reduced;
    final d = math.min(math.max(0.0, dt), _T.maxTicks * _T.tick);
    var pending = _acc + d;
    var ticks = 0;
    while (pending >= _T.tick && ticks < _T.maxTicks) {
      sim.step();
      pending -= _T.tick;
      ticks++;
    }
    _acc = math.min(pending, _T.tick);
    sim.wordLevels();
  }

  /// Runs [n] ticks at once (a preview).
  void run(int n) {
    for (var i = 0; i < n; i++) {
      sim.step();
    }
    sim.wordLevels();
  }

  void restartScript() {
    sim
      ..clock = 0
      ..hold = 0;
  }

  void touched(double hold) => sim.hold = hold;

  void grab(double angle, double hold) {
    sim
      ..hold = hold
      ..dragging = true
      ..omega = 0;
    _grabTheta = sim.theta;
    _grabPhi = angle;
  }

  void drag(double angle, double maxSwing, double rubber) {
    if (!sim.dragging) return;
    var d = angle - _grabPhi;
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    final raw = _grabTheta + d;
    final over = raw.abs() - maxSwing;
    sim.theta = over > 0
        ? (raw < 0 ? -1 : 1) * (maxSwing + over * rubber)
        : raw;
  }

  void release(double spin, double maxSpin, double hold) {
    if (!sim.dragging) return;
    sim
      ..dragging = false
      ..omega = spin.clamp(-maxSpin, maxSpin)
      ..hold = hold;
  }

  /// Whether anything still changes: a tube still settling, the sign still swinging, or the script.
  bool get busy {
    if (sim.looping || sim.hold > 0 || sim.dragging) return true;
    if (sim.theta.abs() > 1e-4 || sim.omega.abs() > 1e-4) return true;
    for (var i = 0; i < sim.level.length; i++) {
      final w = sim.word[i];
      final goal = sim.on[w] == 1 ? 1.0 : 0.0;
      if ((sim.level[i] - goal).abs() > 2e-3 &&
          !(i == sim.faulty && sim.on[w] == 1))
        return true;
      if (i == sim.faulty && sim.on[w] == 1)
        return true; // its stutter never ends while lit
    }
    return sim.time - sim.sagAt < _T.sagTime;
  }
}
