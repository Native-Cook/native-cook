import 'dart:math' as math;

/// The little picture at the right of a suggestion card.
enum MorphingMicPillGlyph { ball, medal, court }

/// A question the panel offers, and the answer it shows for it.
class MorphingMicPillSuggestion {
  const MorphingMicPillSuggestion({
    required this.question,
    required this.glyph,
    required this.lead,
    required this.detailTitle,
    required this.detail,
  });

  final String question;
  final MorphingMicPillGlyph glyph;
  final String lead;
  final String detailTitle;
  final String detail;
}

const morphingMicPillSuggestions = [
  MorphingMicPillSuggestion(
    question: 'Why is grass so different\nin tennis?',
    glyph: MorphingMicPillGlyph.ball,
    lead:
        'Grass plays faster and lower than other surfaces, so points stay shorter and timing matters more.',
    detailTitle: 'What changes',
    detail:
        'Balls skid and rise less after landing, and a good serve gets through the court quickly.',
  ),
  MorphingMicPillSuggestion(
    question: 'What makes a serve\nan ace?',
    glyph: MorphingMicPillGlyph.medal,
    lead:
        'An ace is a legal serve the receiver cannot touch, so the point is over after a single shot.',
    detailTitle: 'Where it lands',
    detail:
        "Most aces go out wide or down the centre line, where the receiver's reach is longest.",
  ),
  MorphingMicPillSuggestion(
    question: 'How does clay change\nthe game?',
    glyph: MorphingMicPillGlyph.court,
    lead:
        'Clay slows the ball down and makes it bounce higher, so rallies run long and patience wins.',
    detailTitle: 'What changes',
    detail:
        'Players slide into their shots, and heavy topspin is rewarded more than raw pace.',
  ),
];

/// Layout and timing, in the Swift build's points and seconds.
abstract final class MicMetrics {
  static const width = 350.0;
  static const height = 400.0;
  static const radius = 36.0;
  static const inset = 22.0;
  static const headingY = 30.0;
  static const cardsY = 72.0;
  static const cardHeight = 62.0;
  static const cardGap = 8.0;
  static const answerInset = 28.0;
  static const answerY = 36.0;
  static const rise = 10.0;
  static const pressDip = .04;

  static const barY = 334.0;
  static const barHeight = 40.0;
  static const sideX = 42.0;
  static const micWidth = 76.0;
  static const thinkWidth = 126.0;
  static const recordWidth = 138.0;
  static const recordHeight = 46.0;
  static const fieldWidth = 210.0;
  static const fieldHeight = 44.0;
  static const recordShift = 40.0;
  static const nudge = 260.0;
  static const holdDelay = .2;

  static const barWidth = 2.5;
  static const barPitch = 7.0;
  static const barMin = 4.0;
  static const barMax = 18.0;

  static const veilEdge = 110.0;
  static const veilIn = .7;
  static const sheenPeriod = 1.6;
  static const sheenWidth = 300.0;
  static const sheenTilt = 18.0;
  static const wobbleKick = 52.0;
  static const pulse = .9;

  static const cardsIn = .6;
  static const answerIn = 1.0;
  static const answerDelay = .15;
  static const contentOut = .2;
  static const stagger = .18;

  /// autoPlay period, seconds.
  static const loop = 8.8;

  /// After a touch, or once the field is closed, the loop waits this long before it starts over.
  static const resume = 3.0;
}

/// The autoPlay loop: press and tap the first card, hold the mic for a moment, press and tap "+".
const micScript = <(double, int)>[
  (.8, 0),
  (.95, 1),
  (4.6, 2),
  (6.0, 3),
  (6.9, 4),
  (7.05, 5),
];

/// Where the veil's front has to be for the heading and each card to feel it.
const micWobbleLines = [
  MicMetrics.headingY - 20,
  MicMetrics.cardsY - 10,
  MicMetrics.cardsY + MicMetrics.cardHeight + MicMetrics.cardGap - 10,
  MicMetrics.cardsY + (MicMetrics.cardHeight + MicMetrics.cardGap) * 2 - 10,
];

const micBarRates = [9.1, 7.3, 11.2, 8.4, 10.3, 6.7, 12.1];
const micBarRipples = [17.0, 13.6, 19.3, 15.1, 12.2, 18.4, 14.3];
const micBarPhases = [.3, 1.9, 4.1, 2.6, 5.2, 3.3, .9];

/// A value that follows its target like a spring (mass 1, stiffness omega², damping 2·zeta·omega),
/// integrated per frame as in Swift.
class Chase {
  Chase(this.x);
  double x;
  double v = 0;

  void step(double target, double omega, double zeta, double dt) {
    v += (omega * omega * (target - x) - 2 * zeta * omega * v) * dt;
    x += v * dt;
  }

  bool settledAt(double target) => (x - target).abs() + v.abs() < 1e-3;
}

/// Moves [x] towards [target], the same share of the distance in the same time at any frame rate.
double micApproach(double x, double target, double rate, double dt) =>
    x + (target - x) * (1 - math.exp(-rate * dt));

/// Top of the veil for a sweep that is [progress] (0…1) done.
double micVeilFront(double progress) {
  final eased = 1 - math.pow(1 - progress, 3);
  return MicMetrics.height - (MicMetrics.height + MicMetrics.veilEdge) * eased;
}

/// How far a row has come in, 0…1: [order] 0 is the first to arrive.
double micRowProgress(double progress, int order, int rows) {
  final window = 1 - MicMetrics.stagger * (rows - 1);
  final p = ((progress - order * MicMetrics.stagger) / window).clamp(0.0, 1.0);
  return 1 - math.pow(1 - p, 3).toDouble();
}

/// Opacity of one letter of the thinking label: a bright band runs through the word.
double micShimmer(int index, int count, double time) {
  final cycle = time / MicMetrics.sheenPeriod;
  final band = (cycle - cycle.floorToDouble()) * (count + 8) - 4;
  final d = index - band;
  return .45 + .55 * math.exp(-d * d / 5);
}

/// Level of bar [i] at [time], 0…1.
double micBarLevel(int i, double time) =>
    (.5 +
            .34 * math.sin(time * micBarRates[i] + micBarPhases[i]) +
            .22 * math.sin(time * micBarRipples[i] + micBarPhases[6 - i]))
        .clamp(0.0, 1.0);

/// Per-frame state: what the panel is doing and everything that eases after it (Swift's
/// `Simulation`, stepped the same way).
class MicSim {
  double time = 0;
  double clock = 0;
  int step = 0;
  bool looping = false;
  double hold = 0;

  /// The suggestion whose answer is laid out; -1 for a typed question.
  int asked = 0;
  bool answering = false;
  bool thinking = false;
  double thinkAt = 0;
  bool micDown = false;
  bool micByLoop = false;
  double micAt = 0;
  bool recording = false;
  double recordAt = 0;

  /// The control under the finger: 0…2 a card, 3 "+", 4 the keyboard button; -1 none.
  int pressed = -1;

  double veilIn = 0;
  double veilAlpha = 0;
  final wobble = [Chase(0), Chase(0), Chase(0), Chase(0)];
  final kicked = [false, false, false, false];
  double cards = 1;
  double answer = 0;
  final width = Chase(MicMetrics.micWidth);
  final height = Chase(MicMetrics.barHeight);
  final sides = Chase(1);
  double think = 0;
  double rec = 0;
  double type = 0;
  final press = [0.0, 0.0, 0.0, 0.0, 0.0];

  /// A user recording started this frame (the widget fires the haptic and the callback).
  bool recordStarted = false;

  void touch() => hold = MicMetrics.resume;

  void ask(int index) {
    if (thinking) return;
    asked = index;
    answering = false;
    thinking = true;
    thinkAt = time;
    veilIn = 0;
    veilAlpha = 1;
    for (var i = 0; i < 4; i++) {
      kicked[i] = false;
    }
  }

  void reset() {
    thinking = false;
    answering = false;
  }

  void micPress({required bool byLoop}) {
    if (thinking) return;
    micDown = true;
    micByLoop = byLoop;
    micAt = time;
  }

  /// True when a recording ended; a short tap only nudges the capsule.
  bool micRelease() {
    if (!micDown) return false;
    micDown = false;
    if (recording) {
      recording = false;
      return true;
    }
    width.v += MicMetrics.nudge;
    return false;
  }

  void _run(int action) {
    switch (action) {
      case 0:
        pressed = 0;
      case 1:
        pressed = -1;
        ask(0);
      case 2:
        micPress(byLoop: true);
      case 3:
        micRelease();
      case 4:
        pressed = 3;
      default:
        pressed = -1;
        reset();
    }
  }

  void advance(
    double rawDt, {
    required bool typing,
    required double thinkingTime,
    required bool still,
  }) {
    final dt = math.min(rawDt, .064);
    if (dt <= 0) return;
    time += dt;

    // The loop stays away while a finger is at work, and until the answer it asked for has been read.
    if (typing || (micDown && !micByLoop) || (hold > 0 && thinking)) {
      hold = MicMetrics.resume;
    }
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        clock = 0;
        step = 0;
        pressed = -1;
        micDown = false;
        recording = false;
        reset();
      }
    } else if (looping) {
      clock += dt;
      if (clock >= MicMetrics.loop) {
        clock -= MicMetrics.loop;
        step = 0;
      }
      while (step < micScript.length && clock >= micScript[step].$1) {
        _run(micScript[step].$2);
        step++;
      }
    }

    if (thinking && time - thinkAt >= thinkingTime) {
      thinking = false;
      answering = true;
      answer = -MicMetrics.answerDelay;
    }
    if (micDown && !recording && time - micAt >= MicMetrics.holdDelay) {
      recording = true;
      recordAt = time;
      if (!micByLoop) recordStarted = true;
    }

    if (thinking) {
      veilIn = still ? 1 : math.min(1, veilIn + dt / MicMetrics.veilIn);
    } else if (veilAlpha < .01) {
      veilIn = 0;
    }
    veilAlpha = micApproach(veilAlpha, thinking ? 1 : 0, 5, dt);
    final front = micVeilFront(veilIn);
    for (var i = 0; i < 4; i++) {
      if (thinking && !still && !kicked[i] && front < micWobbleLines[i]) {
        kicked[i] = true;
        wobble[i].v += i.isEven
            ? MicMetrics.wobbleKick
            : -MicMetrics.wobbleKick;
      }
      wobble[i].step(0, 13, .3, dt);
    }
    answer = answering
        ? math.min(1, answer + dt / MicMetrics.answerIn)
        : math.max(0, answer - dt / MicMetrics.contentOut);
    // The cards wait for the answer to be gone before they come back.
    if (answering) {
      cards = math.max(0, cards - dt / MicMetrics.contentOut);
    } else if (answer <= 0) {
      cards = math.min(1, cards + dt / MicMetrics.cardsIn);
    }

    width.step(widthTarget(typing), 17, .55, dt);
    height.step(heightTarget(typing), 17, .55, dt);
    sides.step(thinking ? 0 : 1, 15, .5, dt);
    think = micApproach(think, thinking && !typing ? 1 : 0, 14, dt);
    rec = micApproach(rec, recording ? 1 : 0, 14, dt);
    type = micApproach(type, typing ? 1 : 0, 14, dt);
    for (var i = 0; i < press.length; i++) {
      press[i] = micApproach(press[i], pressed == i ? 1 : 0, 30, dt);
    }
  }

  double widthTarget(bool typing) => typing
      ? MicMetrics.fieldWidth
      : thinking
      ? MicMetrics.thinkWidth
      : recording
      ? MicMetrics.recordWidth
      : MicMetrics.micWidth;

  double heightTarget(bool typing) => typing
      ? MicMetrics.fieldHeight
      : recording
      ? MicMetrics.recordHeight
      : MicMetrics.barHeight;

  /// Nothing left to ease: the ticker may sleep (only when the loop is off).
  bool still(bool typing) {
    if (thinking || micDown || veilAlpha > 1e-3) return false;
    if (answering ? answer < 1 || cards > 0 : answer > 0 || cards < 1) {
      return false;
    }
    if (!width.settledAt(widthTarget(typing)) ||
        !height.settledAt(heightTarget(typing)) ||
        !sides.settledAt(1)) {
      return false;
    }
    for (final w in wobble) {
      if (!w.settledAt(0)) return false;
    }
    if ((think).abs() > 1e-3 ||
        (rec).abs() > 1e-3 ||
        (type - (typing ? 1 : 0)).abs() > 1e-3) {
      return false;
    }
    for (var i = 0; i < press.length; i++) {
      if ((press[i] - (pressed == i ? 1 : 0)).abs() > 1e-3) return false;
    }
    return true;
  }
}
