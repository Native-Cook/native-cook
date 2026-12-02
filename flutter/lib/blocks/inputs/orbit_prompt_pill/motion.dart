import 'dart:math' as math;

/// Geometry and timing of the Orbit Prompt Pill (Swift's `Metrics`), in points and seconds.
abstract final class OrbitMetrics {
  static const width = 350.0;
  static const height = 300.0;
  static const pillWidth = 330.0;
  static const pillHeight = 52.0;
  static const pillX = (width - pillWidth) / 2;
  static const pillY = (height - pillHeight) / 2;

  /// Centre of "+" from the pill's left end, and where the text starts.
  static const plusX = 27.0;
  static const fieldX = 50.0;
  static const sendSize = 38.0;

  /// Centre of the send button, in the component's box.
  static const sendX = pillX + pillWidth - 7 - sendSize / 2;
  static const fieldWidth = pillWidth - fieldX - sendSize - 16;
  static const pressDip = 0.08;

  /// The pill grows from this scale as it fades in.
  static const introScale = 0.92;

  static const maxTags = 6;
  static const chipHeight = 22.0;
  static const chipGap = 5.0;
  static const chipInset = 30.0;

  /// A chip starts this far down, hidden behind the pill.
  static const chipTravel = 28.0;
  static const chipStagger = 0.15;

  static const maxPhotos = 7;
  static const photoRadius = 12.0;
  static const orbitX = 116.0;
  static const orbitY = 92.0;
  static const orbitShift = 6.0;
  static const tilt = -0.19;
  static const startAngle = -1.12;
  static const nearAngle = -0.7;

  /// Turns per second.
  static const speed = 0.2;
  static const midScale = 0.87;
  static const depthScale = 0.25;

  static const openDelay = 0.3;
  static const settle = 0.25;
  static const sweepDelay = 0.55;
  static const sweepTime = 0.5;
  static const sweepWidth = 110.0;
  static const burstDelay = 0.7;
  static const burstStagger = 0.06;
  static const foldTime = 0.55;
  static const foldStagger = 0.04;
  static const spiral = 2.4;
  static const pulseKick = 5.0;
  static const rippleTime = 0.5;
  static const rippleGrow = 0.9;
  static const blink = 1.1;

  // autoPlay loop: typing starts, the send button is pressed, the prompt is sent.
  static const typeAt = 0.8;
  static const pressAt = 7.45;
  static const sendAt = 7.6;
  static const loop = 9.4;

  /// After a touch, or once the field is left empty, the loop waits this long before it starts over.
  static const resume = 3.0;

  /// Side of each picture at scale 1.
  static const sizes = <double>[84, 66, 78, 62, 74, 68, 72];
}

typedef _K = OrbitMetrics;

const _rhythm = [0.09, 0.07, 0.11, 0.06, 0.13, 0.08, 0.06, 0.1, 0.07, 0.12];

/// When the loop types letter [index] of [script]; a new word takes a little longer.
double typedAt(int index, String script) {
  var t = _K.typeAt;
  for (var i = 0; i < index; i++) {
    t += _rhythm[i % _rhythm.length] + (script[i] == ' ' ? 0.08 : 0);
  }
  return t;
}

/// A value that follows its target like a spring (mass 1, stiffness omega², damping 2·zeta·omega).
class Chase {
  Chase(this.x);
  double x;
  double v = 0;

  void step(double target, double omega, double zeta, double dt) {
    v += (omega * omega * (target - x) - 2 * zeta * omega * v) * dt;
    x += v * dt;
  }
}

double approach(double x, double target, double rate, double dt) =>
    x + (target - x) * (1 - math.exp(-rate * dt));

enum OrbitStage { closed, open, folding }

/// Per-frame state: the ring, the chips and everything that eases after them (Swift's `Simulation`).
class OrbitSim {
  OrbitSim({required this.base}) : count = base;

  double time = 0;
  double clock = 0;
  bool looping = false;
  double hold = 0;
  int typed = 0;
  bool scripted = false;
  bool pressed = false;
  bool sent = false;

  bool hasText = false;
  double lastEdit = -10;
  OrbitStage stage = OrbitStage.closed;
  double openAt = 0;
  double foldAt = 0;
  double toSend = 0;
  int base;
  int count;
  final bornAt = List.filled(_K.maxPhotos, 0.0);
  final gone = List.filled(_K.maxTags, false);

  double intro = 0;
  double ink = 1;
  double fieldAlpha = 1;
  double sendPress = 0;
  final pulse = Chase(1);
  double pulseAt = double.infinity;
  double rippleAt = -10;
  double plusTurn = 0;
  final plusSpin = Chase(0);
  final chips = List.generate(_K.maxTags, (_) => Chase(0));
  final out = List.generate(_K.maxPhotos, (_) => Chase(0));
  final slot = List.generate(_K.maxPhotos, (_) => Chase(0));

  /// A text the loop wants in the field.
  String? pendingText;

  void touch() => hold = _K.resume;

  void edited({required bool hasText}) {
    this.hasText = hasText;
    lastEdit = time;
  }

  bool attach() {
    if (count >= _K.maxPhotos || stage == OrbitStage.folding) return false;
    bornAt[count] = time;
    count += 1;
    plusTurn += 90;
    return true;
  }

  void send() {
    hasText = false;
    fieldAlpha = 0;
    if (stage == OrbitStage.open) {
      _fold(1);
      pulseAt = time + _K.foldTime;
    } else {
      pulseAt = time;
    }
  }

  void _fold(double toSend) {
    stage = OrbitStage.folding;
    foldAt = time;
    this.toSend = toSend;
  }

  void _close() {
    stage = OrbitStage.closed;
    count = base;
    for (var i = 0; i < _K.maxPhotos; i++) {
      out[i]
        ..x = 0
        ..v = 0;
    }
    for (var i = 0; i < _K.maxTags; i++) {
      gone[i] = false;
    }
  }

  void advance(
    double dt, {
    required bool engaged,
    required String script,
    required bool still,
  }) {
    dt = math.min(dt, 0.064);
    if (dt <= 0) return;
    time += dt;

    if (engaged) hold = _K.resume;
    if (hold > 0) {
      hold -= dt;
      if (hold <= 0 && looping) {
        clock = 0;
        typed = 0;
        sent = false;
      }
    } else if (looping) {
      clock += dt;
      if (clock >= _K.loop) {
        clock -= _K.loop;
        typed = 0;
        sent = false;
      }
      var letters = 0;
      while (letters < script.length && clock >= typedAt(letters, script)) {
        letters += 1;
      }
      if (clock < _K.sendAt && letters != typed) {
        typed = letters;
        scripted = true;
        pendingText = script.substring(0, letters);
        edited(hasText: letters > 0);
      }
      pressed = clock >= _K.pressAt && clock < _K.sendAt;
      if (clock >= _K.sendAt && !sent) {
        sent = true;
        scripted = false;
        pendingText = '';
        send();
      }
    }

    switch (stage) {
      case OrbitStage.closed
          when (hasText && time - lastEdit >= _K.openDelay) || count > base:
        stage = OrbitStage.open;
        openAt = time;
        final wait = hasText ? _K.burstDelay : 0.0;
        for (var i = 0; i < count; i++) {
          slot[i]
            ..x = i / count
            ..v = 0;
          bornAt[i] = time + wait + i * _K.burstStagger;
        }
      case OrbitStage.open when !hasText && count <= base:
        _fold(0);
      case OrbitStage.folding
          when time - foldAt >= _K.foldTime + _K.foldStagger * count:
        _close();
      default:
        break;
    }
    if (time >= pulseAt) {
      pulseAt = double.infinity;
      rippleAt = time;
      pulse.v += _K.pulseKick;
    }

    intro = approach(intro, 1, 7, dt);
    ink = approach(ink, time - lastEdit > _K.settle ? 1 : 0, 10, dt);
    fieldAlpha = approach(fieldAlpha, 1, 6, dt);
    sendPress = approach(sendPress, pressed ? 1 : 0, 30, dt);
    pulse.step(1, 22, 0.35, dt);
    plusSpin.step(plusTurn, 16, 0.6, dt);
    for (var i = 0; i < _K.maxTags; i++) {
      final up =
          stage == OrbitStage.open &&
          !gone[i] &&
          time >= openAt + i * _K.chipStagger;
      if (still) {
        chips[i].x = approach(chips[i].x, up ? 1 : 0, 12, dt);
      } else {
        chips[i].step(up ? 1 : 0, 15, 0.6, dt);
      }
    }
    for (var i = 0; i < _K.maxPhotos; i++) {
      final live = stage != OrbitStage.closed && i < count && time >= bornAt[i];
      if (still) {
        out[i].x = approach(out[i].x, live ? 1 : 0, 10, dt);
      } else {
        out[i].step(live ? 1 : 0, 9.5, 0.55, dt);
      }
      slot[i].step(i / math.max(count, 1), 8, 0.8, dt);
    }
  }

  /// Nothing left to move: the clock may stop.
  bool get settled {
    if (looping || hold > 0 || stage != OrbitStage.closed || pressed)
      return false;
    if (pulseAt.isFinite || time - rippleAt < _K.rippleTime) return false;
    bool near(double a, double b) => (a - b).abs() < 1e-4;
    if (!near(intro, 1) ||
        !near(ink, 1) ||
        !near(fieldAlpha, 1) ||
        !near(sendPress, 0))
      return false;
    if (!near(pulse.x, 1) ||
        !near(pulse.v, 0) ||
        !near(plusSpin.x, plusTurn) ||
        !near(plusSpin.v, 0))
      return false;
    for (final c in chips) {
      if (!near(c.x, 0) || !near(c.v, 0)) return false;
    }
    for (var i = 0; i < _K.maxPhotos; i++) {
      if (!near(out[i].x, 0) || !near(out[i].v, 0)) return false;
      if (!near(slot[i].x, i / math.max(count, 1)) || !near(slot[i].v, 0))
        return false;
    }
    return true;
  }
}

/// Where one picture is on the ring.
class OrbitSpot {
  int id = 0;
  double size = 0, x = 0, y = 0, scale = 1, alpha = 0, depth = 0;
  bool front = false;
}

/// Lays the ring out for this frame into [spots] (Swift's `ring(_:)`).
void orbitRing(OrbitSim s, List<OrbitSpot> spots, {required bool reduced}) {
  final folding = s.stage == OrbitStage.folding;
  final turn = reduced ? 0.0 : _K.speed * (s.time - s.openAt);
  for (var index = 0; index < spots.length; index++) {
    final fold = folding
        ? ((s.time - s.foldAt - index * _K.foldStagger) / _K.foldTime).clamp(
            0.0,
            1.0,
          )
        : 0.0;
    final pull = fold * fold * fold;
    final reach = (reduced ? 1.0 : s.out[index].x) * (1 - pull);
    final angle =
        2 * math.pi * (s.slot[index].x + turn) +
        _K.startAngle +
        _K.spiral * pull;
    final depth = math.sin(angle - _K.nearAngle);
    final ex = _K.orbitX * math.cos(angle) * reach;
    final ey = _K.orbitY * math.sin(angle) * reach;
    const home = _K.width / 2 + _K.orbitShift;
    spots[index]
      ..id = index
      ..size = _K.sizes[index]
      ..x =
          home +
          (_K.sendX - home) * pull * s.toSend +
          ex * math.cos(_K.tilt) -
          ey * math.sin(_K.tilt)
      ..y = _K.height / 2 + ex * math.sin(_K.tilt) + ey * math.cos(_K.tilt)
      ..scale =
          (_K.midScale + _K.depthScale * depth) *
          (0.3 + 0.7 * reach.clamp(0.0, 1.0))
      ..alpha = (s.out[index].x * (1 - pull) / 0.2).clamp(0.0, 1.0)
      ..depth = depth
      ..front = folding ? s.toSend > 0.5 : depth > 0 && reach > 0.92;
  }
}
