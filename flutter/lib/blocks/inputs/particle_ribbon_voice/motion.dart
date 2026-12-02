import 'dart:math' as math;
import 'dart:typed_data';

/// Every colour, size and copy token of the block on the 402 x 874 pt canvas (Kotlin `ParticleRibbonVoiceTheme`).
abstract final class PrvTheme {
  static const refW = 402.0;
  static const page = 0x030304;
  static const ink = 0xFDFDFE;
  static const greeting = 0x95959A;
  static const ramp = [
    [231 / 255, 185 / 255, 74 / 255],
    [110 / 255, 220 / 255, 128 / 255],
    [39 / 255, 211 / 255, 230 / 255],
  ];

  static const y0 = 476.0;
  static const amp = 24.0;
  static const wavelength = 402.0;
  static const waveP0 = -.07;
  static const wdIdle = 26.0;
  static const wdLevel = 20.0;
  static const wdThread = 6.0;
  static const wdSpeak = 7.0;
  static const ampLevel = 4.5;
  static const stripTop = 330.0;
  static const stripBottom = 600.0;

  static const twistAmp = .55;
  static const twistLength = 300.0;
  static const twistPhase = 1.0;
  static const twistSlope = .4;
  static const tailLeft = -1.4;
  static const tailRight = 0.0;
  static const tailWidth = 55.0;

  static const greetingText = 'Hey Mara,';
  static const idle = 'How can I help you?';
  static const listening = 'I’m listening';
  static const reply = ['Booked', 'for', '8', 'pm.'];
  static const ask = ['Book', 'a', 'table', 'for', 'two', 'at', 'eight'];
  static const hold = 'Hold to talk';
  static const release = 'Release to send';
  static const states = ['Ready', 'Listening', 'Thinking', 'Answering'];
}

/// Everything the shader reads, in the shader's own uniform shapes. Fixed buffers, reused frame to frame.
class PrvFrame {
  double phase = 0; // loop phase 0 .. 1
  final line = Float64List(4); // y0, amplitude, wavelength, wave phase (cycles)
  final sheet = Float64List(4); // width, level, gain, bloom
  final twA = Float64List(4); // idle twist: amplitude, length, phase, slope
  final twB = Float64List(4); // tails: left, right, width, 0
  final think = Float64List(4); // amount, centre x, pitch, 0
  final pul = Float64List(32); // 8 x [x, amplitude, half width, velocity]
  final win = Float64List(8); // 2 x [x, strength, face-on angle, half width]
  final winB = Float64List(8); // 2 x [finger y, opening, bulge, 0]
  final bump = Float64List(8); // 2 x [x, height, half width, velocity]
  final opt = Float64List(4); // dust, loosening, p3, lift
  final extra = Float64List(4); // direction cue (reduced motion), 0, 0, 0

  void copyFrom(PrvFrame o) {
    phase = o.phase;
    line.setAll(0, o.line);
    sheet.setAll(0, o.sheet);
    twA.setAll(0, o.twA);
    twB.setAll(0, o.twB);
    think.setAll(0, o.think);
    pul.setAll(0, o.pul);
    win.setAll(0, o.win);
    winB.setAll(0, o.winB);
    bump.setAll(0, o.bump);
    opt.setAll(0, o.opt);
    extra.setAll(0, o.extra);
  }
}

/// The live state (Kotlin `ParticleRibbonVoiceMotion.Live`).
class PrvLive {
  double t = 0;
  int mode = 0; // idle, listening, thinking, speaking
  double modeT = 0;
  int talk = 0; // 1 + the finger's id while a finger holds the talk
  double talkY0 = 0, talkLevel = 0, hold = 0, level = 0;
  double base = PrvTheme.wdIdle, baseV = 0, think = 0, thinkV = 0;
  double waveP = 0, idleP = 0, acc = 0;
  final pul = Float64List(PrvMotion._pl * 8);
  final win = Float64List(2 * PrvMotion.wl);
  final bump = Float64List.fromList([
    0,
    0,
    0,
    PrvMotion.bumpWidth,
    99,
    1,
    0,
    0,
    0,
    PrvMotion.bumpWidth,
    99,
    1,
  ]);
  double talkX = 0, talkY = 0, talkT = 0, talkVy = 0;
  final sg = Int32List(4);
  int cross = 0, words = 0, dots = 0, fromMode = 0;
  final cap = Float64List(PrvMotion.captionLayers);
  double quiet = 0, gainIn = 0, gain = 0;
  final wordT = Float64List.fromList(List.filled(PrvMotion.maxWords, -1.0));
}

/// The loop, the live state machine and the numbers the shader reads (Kotlin `ParticleRibbonVoiceMotion`,
/// itself RN `prv-motion.ts`). Every autoplay frame is a pure function of the loop time.
abstract final class PrvMotion {
  static const loop = 9.0;

  static const tPress = .55;
  static const tRelease = 3.0;
  static const tSpeak = 4.4;
  static const tIdleBack = 6.5;
  static const tCaptionBack = 7.1;
  static const tGrab = 6.6;
  static const tLetGo = 7.4;
  static const tThinkIn = 3.05;
  static const tThinkOut = 4.4;

  static const widthResponse = .574;
  static const widthZeta = .913;
  static const threadResponse = .5;
  static const threadZeta = 1.0;
  static const windowResponse = .28;
  static const windowZeta = .9;
  static const windowOutResponse = .5;
  static const windowOutZeta = 1.0;

  static const hit = 70.0;
  static const window = 70.0;
  static const openMax = 26.0;
  static const openDy = 90.0;
  static const levelPerPt = 220.0;
  static const levelBase = .25;
  static const cancelBelow = .25;
  static const resumeAfter = 2.0;
  static const resumeEase = .6;
  static const speed = 260.0;
  static const bumpPerVel = 40.0;
  static const bumpMax = 22.0;
  static const bumpWidth = 80.0;
  static const bumpLife = 1.4;
  static const thinkTime = 1.4;
  static const replyEnd = 2.1;

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double mix(double a, double b, double t) => a + (b - a) * t;

  static double smooth(double a, double b, double x) {
    final t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
  }

  static double springAt(double t, double response, double zeta) {
    if (t <= 0) return 0;
    final w = 2 * math.pi / response;
    if (zeta >= 1) return 1 - math.exp(-w * t) * (1 + w * t);
    final wd = w * math.sqrt(1 - zeta * zeta);
    return 1 -
        math.exp(-zeta * w * t) *
            (math.cos(wd * t) + (zeta * w / wd) * math.sin(wd * t));
  }

  static double _swell(double tau, double rise, double fall) =>
      tau < 0 ? math.exp(-(tau / rise) * (tau / rise)) : math.exp(-tau / fall);

  // ---- the voice ----
  static const _user = [
    [.78, .34],
    [1.02, .42],
    [1.3, .55],
    [1.62, .74],
    [1.92, .9],
    [2.2, 1.0],
    [2.5, .8],
    [2.78, .58],
  ];
  static const _reply = [
    [4.42, .55],
    [4.82, .7],
    [5.17, .6],
    [5.52, .5],
  ];
  static const xWord = 201.0;
  static const xRight = 444.0;
  static const xLeft = -42.0;

  static double _userLevel(double t) {
    var keep = 1.0;
    for (final u in _user) {
      keep *= 1 - u[1] * _swell(t - u[0], .07, .3);
    }
    return 1 - keep;
  }

  static double _replyLevel(double t) {
    var keep = 1.0;
    for (final r in _reply) {
      keep *= 1 - r[1] * _swell(t - (r[0] + .05), .07, .3);
    }
    return 1 - keep;
  }

  static const _wIdle = PrvTheme.wdIdle;
  static const _wThread = PrvTheme.wdThread;
  static const _wSpeak = PrvTheme.wdSpeak;
  static const _wdLevel = PrvTheme.wdLevel;
  static const _thinkF = 7 / loop;
  static const _thinkPitch = 6 * math.pi / 402;

  static void _emptyPulses(Float64List out) {
    for (var i = 0; i < 8; i++) {
      out[i * 4] = 0;
      out[i * 4 + 1] = 0;
      out[i * 4 + 2] = 40;
      out[i * 4 + 3] = 0;
    }
  }

  static void _emptyWin(Float64List out) {
    for (var k = 0; k < 2; k++) {
      out[k * 4] = 0;
      out[k * 4 + 1] = 0;
      out[k * 4 + 2] = 0;
      out[k * 4 + 3] = window;
    }
  }

  static void _emptyBump(Float64List out) {
    for (var k = 0; k < 2; k++) {
      out[k * 4] = 0;
      out[k * 4 + 1] = 0;
      out[k * 4 + 2] = bumpWidth;
      out[k * 4 + 3] = 0;
    }
  }

  /// Fills the scalar parts of [f] (Kotlin `buildFrame`); pulses, windows and bumps are the caller's.
  static void _build(
    PrvFrame f, {
    required double phase,
    required double waveP,
    required double amp,
    required double wd,
    required double level,
    required double idleW,
    required double idleP,
    required double think,
    required double thinkU0,
    required double dir,
    required double loose,
    required double gain,
  }) {
    f.phase = phase;
    f.line
      ..[0] = PrvTheme.y0
      ..[1] = amp
      ..[2] = PrvTheme.wavelength
      ..[3] = waveP;
    f.sheet
      ..[0] = wd
      ..[1] = level
      ..[2] = gain
      ..[3] = .7;
    f.twA
      ..[0] = PrvTheme.twistAmp * idleW
      ..[1] = PrvTheme.twistLength
      ..[2] = idleP
      ..[3] = PrvTheme.twistSlope * idleW;
    f.twB
      ..[0] = PrvTheme.tailLeft * idleW
      ..[1] = PrvTheme.tailRight * idleW
      ..[2] = PrvTheme.tailWidth
      ..[3] = 0;
    f.think
      ..[0] = think
      ..[1] = thinkU0
      ..[2] = _thinkPitch
      ..[3] = 0;
    f.opt
      ..[0] = 1
      ..[1] = loose
      ..[2] = 0
      ..[3] = 0;
    f.extra
      ..[0] = dir
      ..[1] = 0
      ..[2] = 0
      ..[3] = 0;
  }

  /// The centre line at x (design pt) for a frame: the twin of lineAt() in the shader, without the finger's bulge.
  static double lineY(double x, PrvFrame f) {
    var y =
        f.line[0] +
        f.line[1] * math.cos(2 * math.pi * (x / f.line[2] - f.line[3]));
    for (var k = 0; k < 2; k++) {
      final d = (x - f.bump[k * 4]) / math.max(f.bump[k * 4 + 2], 1.0);
      y += f.bump[k * 4 + 1] * math.exp(-d * d);
    }
    return y;
  }

  /// The twist angle without the finger's windows: the twin of twistAt() in the shader.
  static double twistBase(double u, PrvFrame f) {
    var a =
        f.twA[0] * math.sin(2 * math.pi * u / f.twA[1] + f.twA[2]) +
        f.twA[3] * ((u - 200) / 402);
    a +=
        f.twB[0] * math.exp(-((u / f.twB[2]) * (u / f.twB[2]))) +
        f.twB[1] * math.exp(-(((402 - u) / f.twB[2]) * ((402 - u) / f.twB[2])));
    a += f.think[0] * (u - f.think[1]) * f.think[2];
    for (var i = 0; i < 8; i++) {
      final x = (u - f.pul[i * 4]) / math.max(f.pul[i * 4 + 2], 1.0);
      a += f.pul[i * 4 + 1] * math.exp(-x * x);
    }
    return a;
  }

  static double _faceOn(double angle) =>
      (angle / math.pi).roundToDouble() * math.pi;

  // ---- autoplay ----
  static const _c = speed;
  static const _fingerX0 = 300.0;
  static const _fingerX1 = 175.0;

  // t0, x0, v, a0, w, tau, life, rise
  static final List<List<double>> _auto = [
    [tPress, xLeft, _c, .9 * math.pi, 64, .9, 1.5, 0],
    for (final u in _user)
      [u[0] - .18, xLeft, _c, math.pi * (.3 + .55 * u[1]), 64, .9, 1.5, 0],
    for (final r in _reply)
      [r[0], xRight, -_c, math.pi * (.3 + .55 * r[1]), 64, .9, 1.3, 0],
    [tLetGo, _fingerX1 - window, -_c, .7 * math.pi, 40, .45, 1.2, .12],
    [tLetGo, _fingerX1 + window, _c, .7 * math.pi, 40, .45, 1.2, .12],
  ];

  /// The loop's flicks: t0, x0, velocity, signed height, half width, life.
  static const _autoBump = [
    [tRelease, 200.0, _c, -14.0, bumpWidth, bumpLife],
  ];

  static double _bumpGate(double age, double life) =>
      smooth(0, .08, age) * (1 - smooth(life - .5, life, age));

  static void _bumpsAt(double t, Float64List out) {
    _emptyBump(out);
    var slot = 0;
    for (var i = _autoBump.length - 1; i >= 0 && slot < 2; i--) {
      final b = _autoBump[i];
      final age = t - b[0];
      if (age < 0 || age > b[5]) continue;
      out[slot * 4] = b[1] + b[2] * age;
      out[slot * 4 + 1] = b[3] * _bumpGate(age, b[5]);
      out[slot * 4 + 2] = b[4];
      out[slot * 4 + 3] = b[2];
      slot++;
    }
  }

  /// When each reply word appears (the same numbers drive the live engine).
  static final wordAt = [for (final r in _reply) r[0] + (xRight - xWord) / _c];

  static void _pulsesAt(double t, Float64List out) {
    _emptyPulses(out);
    var slot = 0;
    for (var i = _auto.length - 1; i >= 0 && slot < 8; i--) {
      final p = _auto[i];
      final age = t - p[0];
      if (age < 0 || age > p[6]) continue;
      final gate =
          smooth(0, math.max(p[7], 1e-3), age) *
          (1 - smooth(p[6] - .5, p[6], age));
      out[slot * 4] = p[1] + p[2] * age;
      out[slot * 4 + 1] = p[3] * math.exp(-age / p[5]) * gate;
      out[slot * 4 + 2] = p[4];
      out[slot * 4 + 3] = p[2];
      slot++;
    }
  }

  static double _baseWidth(double t) =>
      _wIdle +
      (_wThread - _wIdle) * springAt(t - tRelease, widthResponse, widthZeta) +
      (_wSpeak - _wThread) * springAt(t - tSpeak, widthResponse, widthZeta) +
      (_wIdle - _wSpeak) * springAt(t - tIdleBack, widthResponse, widthZeta);

  static double wrap(double t) => ((t % loop) + loop) % loop;

  /// The loop at time t without the finger: the sheet, the twists, the thread.
  static void _frameNoWindow(double tIn, PrvFrame f) {
    final t = wrap(tIn);
    final lu = _userLevel(t);
    final lr = _replyLevel(t);
    final level = 1 - (1 - lu) * (1 - lr);
    final base = _baseWidth(t);
    final idleW = clamp01((base - _wThread) / (_wIdle - _wThread));
    final wd =
        base +
        4 * math.sin(2 * math.pi * 2 * t / loop) * idleW +
        _wdLevel * (lu + lr);
    final levelLag = 1 - (1 - _userLevel(t - .2)) * (1 - _replyLevel(t - .2));
    final think =
        springAt(t - tThinkIn, threadResponse, threadZeta) -
        springAt(t - tThinkOut, threadResponse, threadZeta);
    _pulsesAt(t, f.pul);
    _emptyWin(f.win);
    f.winB.fillRange(0, 8, 0);
    _bumpsAt(t, f.bump);
    _build(
      f,
      phase: t / loop,
      waveP: PrvTheme.waveP0 + 3 * t / loop,
      amp: PrvTheme.amp + PrvTheme.ampLevel * levelLag,
      wd: wd,
      level: level,
      idleW: idleW,
      idleP: PrvTheme.twistPhase + 2 * math.pi * t / loop,
      think: clamp01(think),
      thinkU0: 201 + 60 * math.sin(2 * math.pi * _thinkF * (t - tRelease)),
      dir: 0,
      loose: .3 + .7 * level,
      gain: 1,
    );
  }

  /// The parting beat's face-on angle: the field at the grab, a constant of the loop.
  static final double _grabFaceOn = () {
    final f = PrvFrame();
    _frameNoWindow(tGrab, f);
    return _faceOn(twistBase(_fingerX0, f));
  }();

  /// The loop at time t (any real; it wraps), written into [f].
  static void frameAt(double tIn, PrvFrame f) {
    final t = wrap(tIn);
    _frameNoWindow(t, f);
    // the finger of the parting beat: x, y and the window's strength
    final k = smooth(6.75, 7.3, t);
    final e = k * k * (3 - 2 * k);
    final fx = _fingerX0 + (_fingerX1 - _fingerX0) * e;
    final dy = -70 * smooth(6.7, 7.05, t) + 50 * smooth(7.1, 7.38, t);
    final sIn = springAt(t - tGrab, windowResponse, windowZeta);
    final sOut = springAt(t - tLetGo, windowOutResponse, windowOutZeta);
    final fs = clamp01(sIn - sOut);
    if (fs > .001) {
      final cf = lineY(fx, f);
      f.win
        ..[0] = fx
        ..[1] = fs
        ..[2] = _grabFaceOn
        ..[3] = window
        ..[4] = 0
        ..[5] = 0
        ..[6] = 0
        ..[7] = window;
      f.winB
        ..fillRange(0, 8, 0)
        ..[0] = cf + dy
        ..[1] = openMax * clamp01(dy.abs() / openDy)
        ..[2] = .3;
    }
  }

  // ---- the caption ----
  /// Line 2's layers, 0 .. 1 each: [question, listening, dot 1..3, word 1..7, tint of word 1..7].
  static const captionLayers = 19;
  static const maxWords = 7;
  static const tintFor = .24;
  static const tint = .35;
  static const _out = .1;
  static const _in = .14;
  static double _outAt(double t, double a) => smooth(a, a + _out, t);
  static double _inAt(double t, double a) =>
      smooth(a + .7 * _out, a + .7 * _out + _in, t);

  static void captionAt(double tIn, Float64List out) {
    final t = wrap(tIn);
    out.fillRange(0, captionLayers, 0);
    out[0] = clamp01(1 - _outAt(t, tPress) + _inAt(t, tCaptionBack));
    out[1] = _inAt(t, tPress) * (1 - _outAt(t, tRelease));
    final dots = _inAt(t, tRelease) * (1 - _outAt(t, tSpeak));
    out[2] = dots * smooth(tRelease + .12, tRelease + .2, t);
    out[3] =
        dots *
        smooth(tRelease + .25 / _thinkF, tRelease + .25 / _thinkF + .08, t);
    out[4] =
        dots *
        smooth(tRelease + .75 / _thinkF, tRelease + .75 / _thinkF + .08, t);
    final words = 1 - _outAt(t, tCaptionBack);
    for (var i = 0; i < wordAt.length; i++) {
      out[5 + i] = words * smooth(wordAt[i], wordAt[i] + .06, t);
      out[5 + maxWords + i] = t >= wordAt[i]
          ? out[5 + i] * (1 - smooth(wordAt[i], wordAt[i] + tintFor, t))
          : 0;
    }
  }

  // ---- the request ----
  static const _askSyllables = [1, 1, 2, 1, 1, 1, 1];
  static const _askFrom = .78;
  static const _askStep = (tRelease - _askFrom) / 8;
  static const askLayers = maxWords + 1;

  static void askAt(double tIn, Float64List out) {
    final t = wrap(tIn);
    out.fillRange(0, askLayers, 0);
    final gone = 1 - smooth(tCaptionBack, tCaptionBack + .2, t);
    var heard = 0;
    for (var i = 0; i < _askSyllables.length && i < maxWords; i++) {
      final at = _askFrom + heard * _askStep;
      out[i] = smooth(at, at + .12, t) * gone;
      heard += _askSyllables[i];
    }
    out[maxWords] =
        smooth(tPress - .06, tPress + .06, t) *
        (1 - smooth(tRelease - .06, tRelease + .06, t));
  }

  /// The ribbon's state at loop time t: 0 idle, 1 listening, 2 thinking, 3 speaking.
  static int stateAt(double tIn) {
    final t = wrap(tIn);
    if (t >= tPress && t < tRelease) return 1;
    if (t >= tRelease && t < tSpeak) return 2;
    if (t >= tSpeak && t < tIdleBack) return 3;
    return 0;
  }

  // ---- live ----
  static const _pl = 8;
  static const wl = 11;
  static const _bl = 6;

  static final _scratch = PrvFrame();

  static PrvLive liveRest() {
    frameAt(0, _scratch);
    final s = PrvLive()
      ..waveP = _scratch.line[3]
      ..idleP = _scratch.twA[2];
    captionAt(0, s.cap);
    return s;
  }

  /// Takes the live state over from the loop at time t (a touch during autoplay): nothing jumps.
  static void liveFromLoop(PrvLive s, double tIn) {
    final t = wrap(tIn);
    final f = _scratch;
    frameAt(t, f);
    s
      ..t = t
      ..mode = stateAt(t)
      ..modeT = 0
      ..level = f.sheet[1]
      ..base = _baseWidth(t)
      ..baseV = 0
      ..think = f.think[0]
      ..thinkV = 0
      ..waveP = f.line[3]
      ..idleP = f.twA[2]
      ..acc = 0
      ..talk = 0
      ..hold = 0
      ..words = 0
      ..gain = 0;
    s.wordT.fillRange(0, maxWords, -1);
    s.fromMode = s.mode;
    for (var i = 0; i < _pl; i++) {
      final a = f.pul[i * 4 + 1];
      final on = a.abs() > .01;
      s.pul[i * 8] = f.pul[i * 4];
      s.pul[i * 8 + 1] = f.pul[i * 4 + 3];
      s.pul[i * 8 + 2] = a;
      s.pul[i * 8 + 3] = f.pul[i * 4 + 2];
      s.pul[i * 8 + 4] = on ? .2 : 9;
      s.pul[i * 8 + 5] = .9;
      s.pul[i * 8 + 6] = 1.5;
      s.pul[i * 8 + 7] = f.pul[i * 4 + 3] < 0 ? 1 : 0;
    }
    s.win.fillRange(0, s.win.length, 0);
    for (var k = 0; k < 2; k++) {
      final h = f.bump[k * 4 + 1];
      final on = h.abs() > .05;
      s.bump[k * _bl] = f.bump[k * 4];
      s.bump[k * _bl + 1] = f.bump[k * 4 + 3];
      s.bump[k * _bl + 2] = h;
      s.bump[k * _bl + 3] = f.bump[k * 4 + 2];
      s.bump[k * _bl + 4] = on ? .3 : 99;
      s.bump[k * _bl + 5] = bumpLife;
    }
    s.talkVy = 0;
    s.sg.fillRange(0, 4, 0);
    captionAt(t, s.cap);
    s
      ..dots = 0
      ..quiet = 0
      ..gainIn = 0;
  }

  static void _emit(
    PrvLive s,
    double x0,
    double v,
    double a,
    double w,
    double tau,
    double life,
    double speaking,
  ) {
    // reuse a dead slot, else the oldest
    var k = 0;
    var oldest = -1.0;
    for (var i = 0; i < _pl; i++) {
      final age = s.pul[i * 8 + 4];
      if (age >= s.pul[i * 8 + 6]) {
        k = i;
        break;
      }
      if (age > oldest) {
        oldest = age;
        k = i;
      }
    }
    final o = k * 8;
    s.pul[o] = x0;
    s.pul[o + 1] = v;
    s.pul[o + 2] = a;
    s.pul[o + 3] = w;
    s.pul[o + 4] = 0;
    s.pul[o + 5] = tau;
    s.pul[o + 6] = life;
    s.pul[o + 7] = speaking;
  }

  /// Launches a transverse bump from x (design pt) toward the speaking side.
  static void _emitBump(PrvLive s, double x0, double v, double h, double w) {
    var k = 0;
    var oldest = -1.0;
    for (var i = 0; i < 2; i++) {
      final age = s.bump[i * _bl + 4];
      if (age >= s.bump[i * _bl + 5]) {
        k = i;
        break;
      }
      if (age > oldest) {
        oldest = age;
        k = i;
      }
    }
    final o = k * _bl;
    s.bump[o] = x0;
    s.bump[o + 1] = v;
    s.bump[o + 2] = h;
    s.bump[o + 3] = w;
    s.bump[o + 4] = 0;
    s.bump[o + 5] = bumpLife;
  }

  /// Sets the mode (the demo's flow).
  static void liveMode(PrvLive s, int mode) {
    if (s.mode == mode) return;
    s.fromMode = s.mode;
    s.mode = mode;
    s.modeT = 0;
    s.acc = .55; // the first syllable of a phrase leaves almost at once
    if (mode == 3) {
      s.words = 0;
      s.wordT.fillRange(0, maxWords, -1);
    }
    if (mode == 2) s.dots = 0;
  }

  /// A finger comes down (design pt). Returns 1 for talk, 2 for part, 0 for nothing.
  static int liveDown(
    PrvLive s,
    int id,
    double x,
    double y,
    double c,
    bool parts,
    double twist,
  ) {
    s.quiet = 0;
    if (parts && (y - c).abs() <= hit && x > 4 && x < 398) {
      for (var k = 0; k < 2; k++) {
        if (s.win[k * wl] == 0) {
          final o = k * wl;
          s.win[o] = 1;
          s.win[o + 1] = id.toDouble();
          s.win[o + 2] = x;
          s.win[o + 3] = x;
          s.win[o + 4] = 0;
          s.win[o + 5] = 0;
          s.win[o + 6] = _faceOn(twist);
          s.win[o + 7] = y;
          s.win[o + 8] = 0;
          s.win[o + 9] = 0;
          s.win[o + 10] = s.t;
          return 2;
        }
      }
    }
    if (s.talk == 0) {
      s
        ..talk = id + 1
        ..talkY0 = y
        ..talkX = x
        ..talkY = y
        ..talkT = s.t
        ..talkVy = 0
        ..talkLevel = clamp01(levelBase)
        ..hold = 0
        ..gainIn = 1;
      _emit(s, xLeft, _c, .9 * math.pi, 64, .9, 1.5, 0);
      liveMode(s, 1);
      return 1;
    }
    return 0;
  }

  static void liveMove(PrvLive s, int id, double x, double y, double c) {
    s.quiet = 0;
    for (var k = 0; k < 2; k++) {
      final o = k * wl;
      if (s.win[o] == 1 && s.win[o + 1] == id) {
        final nx = math.min(math.max(x, 20.0), 382.0);
        // the finger's horizontal speed, smoothed: the crossings it lets go of leave with it
        final dtv = s.t - s.win[o + 10];
        if (dtv > .004) {
          s.win[o + 9] += ((nx - s.win[o + 3]) / dtv - s.win[o + 9]) * .35;
          s.win[o + 10] = s.t;
        }
        s.win[o + 3] = nx;
        s.win[o + 7] = y;
        s.win[o + 8] = openMax * clamp01((y - c).abs() / openDy);
        return;
      }
    }
    if (s.talk == id + 1) {
      s.talkLevel = clamp01((s.talkY0 - y) / levelPerPt + levelBase);
      s.talkX = x;
      final dtv = s.t - s.talkT;
      if (dtv > .004) {
        s.talkVy += ((y - s.talkY) / dtv - s.talkVy) * .35;
        s.talkY = y;
        s.talkT = s.t;
      }
    }
  }

  /// A finger leaves. Returns 1 when a talk ended long enough to count (the demo then thinks).
  static int liveUp(PrvLive s, int id) {
    s.quiet = 0;
    for (var k = 0; k < 2; k++) {
      final o = k * wl;
      if (s.win[o] == 1 && s.win[o + 1] == id) {
        // the window goes: the crossings leave in opposite directions at 260 pt/s plus the finger's vx
        s.win[o] = 2;
        final xc = s.win[o + 2];
        final vx = s.win[o + 9];
        _emit(s, xc - window, -_c + .4 * vx, .7 * math.pi, 40, .45, 1.2, 0);
        _emit(s, xc + window, _c + .4 * vx, .7 * math.pi, 40, .45, 1.2, 0);
        return 0;
      }
    }
    if (s.talk == id + 1) {
      s.talk = 0;
      s.gainIn = 0;
      if (s.hold < cancelBelow) {
        liveMode(s, 0);
        return 0;
      }
      // the release's flick: the finger's vertical speed launches one bump toward the speaking side
      final h = math.max(-bumpMax, math.min(bumpMax, s.talkVy / bumpPerVel));
      if (h.abs() >= 1.5) _emitBump(s, s.talkX, _c, h, bumpWidth);
      s.talkVy = 0;
      liveMode(s, 2);
      return 1;
    }
    return 0;
  }

  static final _speakAt = [for (final r in _reply) r[0] - _reply[0][0]];

  /// Advances the live state by dt seconds (the demo's flow: listening -> thinking -> speaking -> idle).
  static void liveStep(PrvLive s, double dtIn) {
    final dt = math.min(math.max(dtIn, 0.0), .05);
    final prevT = s.modeT;
    s.t += dt;
    s.modeT += dt;
    s.quiet += s.talk == 0 && s.win[0] != 1 && s.win[wl] != 1 ? dt : 0;
    if (s.talk > 0) {
      s.hold += dt;
      s.talkVy *= math.exp(-dt / .12);
    }
    if (s.mode == 2 && s.modeT >= thinkTime) liveMode(s, 3);
    if (s.mode == 3 && s.modeT >= replyEnd + .9) liveMode(s, 0);
    // level: the finger's while listening, the reply's script while speaking
    var target = 0.0;
    if (s.mode == 1) {
      target = s.talkLevel;
    } else if (s.mode == 3) {
      target = _replyLevel(s.modeT + _reply[0][0]);
    }
    final tau = target > s.level ? .06 : .32;
    s.level += (target - s.level) * (1 - math.exp(-dt / tau));
    // twists: one per syllable while listening (faster when louder), the reply's script while speaking
    if (s.mode == 1) {
      s.acc += (.7 + 2.6 * s.level) * dt;
      if (s.acc >= 1) {
        s.acc -= 1;
        _emit(s, xLeft, speed, math.pi * (.3 + .55 * s.level), 64, .9, 1.5, 0);
      }
    } else if (s.mode == 3) {
      for (var i = 0; i < _speakAt.length; i++) {
        if (prevT <= _speakAt[i] && s.modeT > _speakAt[i]) {
          _emit(
            s,
            xRight,
            -speed,
            math.pi * (.3 + .55 * _reply[i][1]),
            64,
            .9,
            1.3,
            1,
          );
        }
      }
    }
    // the base width and the thread: springs, sub-stepped
    final bTarget = s.mode == 2 ? _wThread : (s.mode == 3 ? _wSpeak : _wIdle);
    const kB = 120.0, cB = 20.0, kT = 157.9, cT = 25.1;
    final tTarget = s.mode == 2 ? 1.0 : 0.0;
    final n = math.max(1, (dt / .004).ceil());
    final h = dt / n;
    for (var i = 0; i < n; i++) {
      s.baseV += (kB * (bTarget - s.base) - cB * s.baseV) * h;
      s.base += s.baseV * h;
      s.thinkV += (kT * (tTarget - s.think) - cT * s.thinkV) * h;
      s.think += s.thinkV * h;
    }
    s.waveP += 3 * dt / loop;
    s.idleP += 2 * math.pi * dt / loop;
    // pulses
    for (var i = 0; i < _pl; i++) {
      final o = i * 8;
      if (s.pul[o + 4] >= s.pul[o + 6]) {
        s.pul[o + 2] = 0;
        continue;
      }
      final x0 = s.pul[o];
      s.pul[o] += s.pul[o + 1] * dt;
      s.pul[o + 4] += dt;
      s.pul[o + 2] *= math.exp(-dt / s.pul[o + 5]);
      // a reply word appears as its twist crosses the middle
      if (s.pul[o + 7] == 1 && x0 > xWord && s.pul[o] <= xWord) {
        if (s.words < maxWords) s.wordT[s.words] = s.t;
        s.words += 1;
      }
    }
    // windows
    for (var k = 0; k < 2; k++) {
      final o = k * wl;
      final st = s.win[o];
      if (st == 0) continue;
      s.win[o + 2] += (s.win[o + 3] - s.win[o + 2]) * (1 - math.exp(-dt / .03));
      final held = st == 1;
      if (held) s.win[o + 9] *= math.exp(-dt / .12);
      final response = held ? windowResponse : windowOutResponse;
      final zeta = held ? windowZeta : windowOutZeta;
      final kk = math.pow(2 * math.pi / response, 2).toDouble();
      final cc = 2 * zeta * math.sqrt(kk);
      for (var i = 0; i < n; i++) {
        s.win[o + 5] +=
            (kk * ((held ? 1.0 : 0.0) - s.win[o + 4]) - cc * s.win[o + 5]) * h;
        s.win[o + 4] += s.win[o + 5] * h;
      }
      if (!held && s.win[o + 4] < .002) {
        s.win[o] = 0;
        s.win[o + 4] = 0;
      }
    }
    // bumps ride along the centre line at 260 pt/s
    for (var k = 0; k < 2; k++) {
      final o = k * _bl;
      if (s.bump[o + 4] >= s.bump[o + 5]) continue;
      s.bump[o] += s.bump[o + 1] * dt;
      s.bump[o + 4] += dt;
    }
    // two fingers: a crossing (the edge of one window) passing under the other finger flips one of four signs
    if (s.win[0] == 1 && s.win[wl] == 1) {
      final xa = s.win[2];
      final xb = s.win[wl + 2];
      const d = window;
      for (var i = 0; i < 4; i++) {
        final v = i == 0
            ? xb - (xa - d)
            : (i == 1
                  ? xb - (xa + d)
                  : (i == 2 ? xa - (xb - d) : xa - (xb + d)));
        final sgn = v > 0 ? 1 : -1;
        if (s.sg[i] != 0 && s.sg[i] != sgn) s.cross += 1;
        s.sg[i] = sgn;
      }
    } else {
      s.sg.fillRange(0, 4, 0);
    }
    // the caption's layers follow the mode: a layer arrives only once the others are (almost) gone
    final kOut = 1 - math.exp(-dt / .035);
    final kIn = 1 - math.exp(-dt / .05);
    final cap = s.cap;
    s.dots = s.mode == 2
        ? 1 +
              (s.modeT >= .25 / _thinkF ? 1 : 0) +
              (s.modeT >= .75 / _thinkF ? 1 : 0)
        : 0;
    // after a reply the sentence stays 600 ms, then the question comes back
    final holdReply = s.mode == 0 && s.fromMode == 3 && s.modeT < .6;
    final want0 = s.mode == 0 && !holdReply ? 1.0 : 0.0;
    final want1 = s.mode == 1 ? 1.0 : 0.0;
    final want2 = s.mode == 2 ? 1.0 : 0.0;
    final want3 = s.mode == 3 || holdReply ? 1.0 : 0.0;
    final g1 = cap[1];
    final g2 = math.max(cap[2], math.max(cap[3], cap[4]));
    var g3 = 0.0;
    for (var i = 5; i < 5 + maxWords; i++) {
      g3 = math.max(g3, cap[i]);
    }
    final g0 = cap[0];
    final open0 = g1 < .25 && g2 < .25 && g3 < .25 ? 1.0 : 0.0;
    final open1 = g0 < .25 && g2 < .25 && g3 < .25 ? 1.0 : 0.0;
    final open2 = g0 < .25 && g1 < .25 && g3 < .25 ? 1.0 : 0.0;
    final open3 = g0 < .25 && g1 < .25 && g2 < .25 ? 1.0 : 0.0;
    cap[0] += (want0 * open0 - cap[0]) * (want0 * open0 > cap[0] ? kIn : kOut);
    cap[1] += (want1 * open1 - cap[1]) * (want1 * open1 > cap[1] ? kIn : kOut);
    for (var i = 0; i < 3; i++) {
      final tg = want2 * open2 * (s.dots > i ? 1.0 : 0.0);
      cap[2 + i] += (tg - cap[2 + i]) * (tg > cap[2 + i] ? kIn : kOut);
    }
    for (var i = 0; i < maxWords; i++) {
      final tg = want3 * open3 * (s.words > i ? 1.0 : 0.0);
      cap[5 + i] +=
          (tg - cap[5 + i]) *
          (tg > cap[5 + i] ? 1 - math.exp(-dt / .02) : kOut);
      final ageW = s.wordT[i] < 0 ? 9.0 : s.t - s.wordT[i];
      cap[5 + maxWords + i] = ageW < tintFor
          ? cap[5 + i] * (1 - smooth(0, tintFor, ageW))
          : 0;
    }
    // the finger's brightness lift: 60 ms in, 320 ms out
    s.gain +=
        ((s.gainIn > 0 ? 1.0 : 0.0) - s.gain) *
        (1 - math.exp(-dt / (s.gainIn > 0 ? .06 : .32)));
  }

  /// The frame the live state draws, written into [f].
  static void liveFrame(PrvLive s, PrvFrame f) {
    final idleW = clamp01((s.base - _wThread) / (_wIdle - _wThread));
    _emptyPulses(f.pul);
    var slot = 0;
    for (var i = 0; i < _pl && slot < 8; i++) {
      final o = i * 8;
      if (s.pul[o + 4] >= s.pul[o + 6]) continue;
      final age = s.pul[o + 4];
      final life = s.pul[o + 6];
      final gate = 1 - smooth(life - .5, life, age);
      f.pul[slot * 4] = s.pul[o];
      f.pul[slot * 4 + 1] = s.pul[o + 2] * gate;
      f.pul[slot * 4 + 2] = s.pul[o + 3];
      f.pul[slot * 4 + 3] = s.pul[o + 1];
      slot++;
    }
    _emptyWin(f.win);
    f.winB.fillRange(0, 8, 0);
    for (var k = 0; k < 2; k++) {
      final o = k * wl;
      if (s.win[o] == 0) continue;
      f.win[k * 4] = s.win[o + 2];
      f.win[k * 4 + 1] = clamp01(s.win[o + 4]);
      f.win[k * 4 + 2] = s.win[o + 6];
      f.win[k * 4 + 3] = window;
      f.winB[k * 4] = s.win[o + 7];
      f.winB[k * 4 + 1] = s.win[o + 8];
      f.winB[k * 4 + 2] = .3;
    }
    _emptyBump(f.bump);
    for (var k = 0; k < 2; k++) {
      final o = k * _bl;
      if (s.bump[o + 4] >= s.bump[o + 5]) continue;
      f.bump[k * 4] = s.bump[o];
      f.bump[k * 4 + 1] =
          s.bump[o + 2] * _bumpGate(s.bump[o + 4], s.bump[o + 5]);
      f.bump[k * 4 + 2] = s.bump[o + 3];
      f.bump[k * 4 + 3] = s.bump[o + 1];
    }
    final wd = s.base + 4 * math.sin(s.idleP * 2) * idleW + _wdLevel * s.level;
    _build(
      f,
      phase: (s.t / loop) % 1,
      waveP: s.waveP,
      amp: PrvTheme.amp + PrvTheme.ampLevel * s.level,
      wd: wd,
      level: s.level,
      idleW: idleW,
      idleP: s.idleP,
      think: clamp01(s.think),
      thinkU0: 201 + 60 * math.sin(2 * math.pi * _thinkF * s.modeT),
      dir: 0,
      loose: .3 + .7 * s.level,
      gain: 1 + .2 * s.gain,
    );
  }

  /// The resting frame under Reduce Motion: a still band whose width follows the level; thinking is a thread.
  static void reducedFrame(int mode, double level, double pulse, PrvFrame f) {
    final wd =
        (mode == 2 ? _wThread + 2 : (mode == 3 ? _wSpeak : _wIdle)) +
        _wdLevel * level;
    _emptyPulses(f.pul);
    _emptyWin(f.win);
    f.winB.fillRange(0, 8, 0);
    _emptyBump(f.bump);
    _build(
      f,
      phase: 0,
      waveP: PrvTheme.waveP0,
      amp: PrvTheme.amp,
      wd: wd,
      level: mode == 2 ? 0 : level,
      idleW: mode == 2 ? 0 : 1,
      idleP: PrvTheme.twistPhase,
      think: 0,
      thinkU0: 201,
      dir: mode == 1 ? 1 : (mode == 3 ? -1 : 0),
      loose: 0,
      gain: mode == 2 ? .75 + .25 * pulse : 1,
    );
  }

  static void _lerp(Float64List out, Float64List x, Float64List y, double w) {
    for (var i = 0; i < out.length; i++) {
      out[i] = x[i] + (y[i] - x[i]) * w;
    }
  }

  /// Blends two frames into [out] (the 600 ms ease back to the loop's rest); b's phases are brought to a's
  /// whole cycle first. [out] may be neither [a] nor [b].
  static void blendFrame(PrvFrame a, PrvFrame b, double w, PrvFrame out) {
    final waveB = b.line[3] + (a.line[3] - b.line[3]).roundToDouble();
    out.phase = b.phase;
    out.line
      ..[0] = mix(a.line[0], b.line[0], w)
      ..[1] = mix(a.line[1], b.line[1], w)
      ..[2] = b.line[2]
      ..[3] = mix(a.line[3], waveB, w);
    _lerp(out.sheet, a.sheet, b.sheet, w);
    final idleB =
        b.twA[2] +
        2 * math.pi * ((a.twA[2] - b.twA[2]) / (2 * math.pi)).roundToDouble();
    out.twA
      ..[0] = mix(a.twA[0], b.twA[0], w)
      ..[1] = b.twA[1]
      ..[2] = mix(a.twA[2], idleB, w)
      ..[3] = mix(a.twA[3], b.twA[3], w);
    _lerp(out.twB, a.twB, b.twB, w);
    out.think
      ..[0] = mix(a.think[0], b.think[0], w)
      ..[1] = mix(a.think[1], b.think[1], w)
      ..[2] = a.think[2]
      ..[3] = 0;
    out.pul.setAll(0, a.pul);
    for (var i = 0; i < 8; i++) {
      out.pul[i * 4 + 1] *= 1 - w;
    }
    out.win.setAll(0, a.win);
    out.bump.setAll(0, a.bump);
    for (var k = 0; k < 2; k++) {
      out.win[k * 4 + 1] *= 1 - w;
      out.bump[k * 4 + 1] *= 1 - w;
    }
    out.winB.setAll(0, a.winB);
    _lerp(out.opt, a.opt, b.opt, w);
    _lerp(out.extra, a.extra, b.extra, w);
  }

  /// The colour ramp at u (0 .. 1 along the ribbon): the twin of rampAt() in the shader.
  static double rampChannel(int i, double u) {
    final a = smooth(.3, .47, u);
    final b = smooth(.49, .66, u);
    final r = PrvTheme.ramp;
    final x = r[0][i] + (r[1][i] - r[0][i]) * a;
    return x + (r[2][i] - x) * b;
  }
}
