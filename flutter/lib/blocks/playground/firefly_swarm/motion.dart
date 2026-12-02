import 'dart:math' as math;
import 'dart:typed_data';

/// The numbers of the swarm, the meadow and the script (Swift `FireflySwarmMetrics`).
abstract final class FireflyMotion {
  // autoPlay, one `loop` in seconds. Every periodic thing (blinks, wind, the hover of a resting
  // firefly, the stars) repeats a whole number of times per loop, so the loop closes cleanly.
  static const loop = 20.0;
  static const tau = math.pi * 2;
  static const w0 = tau / loop;

  // The swarm: `count` fireflies, simulated at a fixed `step` (s), at most `maxSteps` per frame.
  static const count = 150;
  static const step = 1.0 / 60;
  static const maxSteps = 3;
  static const sight = 46.0;
  static const space = 16.0;
  static const cruise = 58.0;
  static const turn = 90.0;
  static const separate = 1.6;
  static const align = 0.5;
  static const cohere = 0.35;
  static const wander = 0.7;
  static const bandTop = 0.28;
  static const bandBottom = 0.84;
  static const margin = 36.0;
  static const edgePush = 1.6;
  static const orbitSpeed = 150.0;
  static const rush = 240.0;
  static const gather = 4.0;
  static const flick = 900.0;
  static const blast = 520.0;
  static const blastReach = 170.0;
  static const holdTime = 0.45;
  static const holdSlop = 14.0;
  static const hush = 1.3;
  static const heldPull = 0.35;
  static const heldReach = 150.0;
  static const syncRate = 1.0;
  static const waveSpeed = 240.0;
  static const syncPull = 7.0;
  static const syncIn = 1.6;
  static const syncOut = 0.45;
  static const driftBack = 1.2;
  static const homeOmega = 3.2;
  // A touch pauses autoPlay; it comes back `resume` s after the finger lifts.
  static const resume = 3.0;

  // The script.
  static const eightFrom = 1.6;
  static const eightTime = 6.6;
  static const eightWidth = 0.22;
  static const eightHeight = 0.14;
  static const eightY = 0.54;
  static const swipeTime = 0.22;
  static const swipeToX = 0.82, swipeToY = 0.4;
  static const pressFrom = 9.4;
  static const pressTime = 3.8;
  static const pressAtX = 0.46, pressAtY = 0.5;
  static const homeFrom = 14.4;
  static const homeTime = 2.6;

  // Glow sprites: a soft halo and a hot core (sprite = points, drawn at 2 px per point).
  static const sprite = 64.0;
  static const ember = 0.1;
  static const halo = [0.62, 0.95, 0.3];
  static const core = [1.0, 0.98, 0.74];

  static const grass = [
    GrassLayer(90, 0.74, 22, 60, 2.5, 4.5, 0x0f1028, 0x4b4579, 0.5),
    GrassLayer(70, 0.86, 50, 120, 3, 6, 0x08091b, 0x3a3664, 0.8),
    GrassLayer(48, 1.01, 96, 210, 4, 8.5, 0x030409, 0x2b2950, 1),
  ];
  static const bucket = 24.0;
  static const bendOmega = 6.0;
  static const bendDamping = 0.35;
  static const bendGain = 0.0045;
  static const bendMax = 0.5;
  static const stars = 56;
  static const meadowTop = 0x14142e;

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

  static double smooth(double t) {
    final x = clamp01(t);
    return x * x * (3 - 2 * x);
  }

  /// A firefly's flash at blink phase [p]: a quick rise, a slower fade, an ember between.
  static double flash(double p) {
    final f = p - p.floorToDouble();
    if (f < 0.1) return ember + (1 - ember) * smooth(f / 0.1);
    return ember + (1 - ember) * math.exp(-(f - 0.1) * 8);
  }
}

class GrassLayer {
  const GrassLayer(
    this.count,
    this.base,
    this.low,
    this.high,
    this.thin,
    this.thick,
    this.color,
    this.tip,
    this.give,
  );
  final int count;
  final double base, low, high, thin, thick;
  final int color, tip;
  final double give;
}

/// The seeded generator the React Native version uses (mulberry32), so the meadow and the swarm match.
class FireflyRandom {
  FireflyRandom(int seed) : _s = seed & 0xFFFFFFFF;
  int _s;

  double next() {
    _s = (_s + 0x6d2b79f5) & 0xFFFFFFFF;
    var t = _s;
    t = ((t ^ (t >> 15)) * (t | 1)) & 0xFFFFFFFF;
    t = (t ^ (t + (((t ^ (t >> 7)) * (t | 61)) & 0xFFFFFFFF))) & 0xFFFFFFFF;
    return (t ^ (t >> 14)) / 4294967296;
  }
}

/// Each firefly's fixed traits: where it rests and how it hovers there, its blink (a whole number of
/// flashes per loop), its depth, its orbit and its wander.
class FireflyTraits {
  FireflyTraits._() {
    final r = FireflyRandom(11);
    for (var i = 0; i < n; i++) {
      homeX[i] = 0.05 + 0.9 * r.next();
      homeY[i] = 0.36 + 0.48 * math.pow(r.next(), 0.8);
      bobX[i] = 6 + 12 * r.next();
      bobY[i] = 4 + 9 * r.next();
      bobXK[i] = 1 + (r.next() * 2).floorToDouble();
      bobYK[i] = 1 + (r.next() * 3).floorToDouble();
      bobXP[i] = r.next() * FireflyMotion.tau;
      bobYP[i] = r.next() * FireflyMotion.tau;
      blinkK[i] = 7 + (r.next() * 7).floorToDouble();
      blinkP[i] = r.next();
      depth[i] = 0.55 + 0.65 * r.next();
      orbit[i] = 30 + 95 * math.pow(r.next(), 0.7).toDouble();
      spin[i] = r.next() < 0.82 ? 1 : -1;
      wanderA[i] = r.next() * FireflyMotion.tau;
      wanderB[i] = r.next() * FireflyMotion.tau;
    }
  }

  static const n = FireflyMotion.count;
  static final shared = FireflyTraits._();

  final homeX = Float64List(n),
      homeY = Float64List(n),
      bobX = Float64List(n),
      bobY = Float64List(n);
  final bobXK = Float64List(n),
      bobYK = Float64List(n),
      bobXP = Float64List(n),
      bobYP = Float64List(n);
  final blinkK = Float64List(n),
      blinkP = Float64List(n),
      depth = Float64List(n),
      orbit = Float64List(n);
  final spin = Float64List(n),
      wanderA = Float64List(n),
      wanderB = Float64List(n);
}

/// Blades: x as a share of the width, height and width in pt, a phase for the wind, a lean.
class FireflyBlades {
  FireflyBlades._(int k) {
    final layer = FireflyMotion.grass[k];
    final r = FireflyRandom(31 + k);
    final n = layer.count;
    x = Float64List(n);
    h = Float64List(n);
    w = Float64List(n);
    p = Float64List(n);
    lean = Float64List(n);
    for (var i = 0; i < n; i++) {
      x[i] = (i + r.next() * 0.9) / n * 1.08 - 0.04;
      h[i] = layer.low + (layer.high - layer.low) * math.pow(r.next(), 1.4);
      w[i] = layer.thin + (layer.thick - layer.thin) * r.next();
      p[i] = r.next() * FireflyMotion.tau;
      lean[i] = (r.next() - 0.5) * 0.35;
    }
  }

  late final Float64List x, h, w, p, lean;

  static final layers = [
    for (var k = 0; k < FireflyMotion.grass.length; k++) FireflyBlades._(k),
  ];
}

class FireflyStars {
  FireflyStars._() {
    final r = FireflyRandom(5);
    for (var i = 0; i < n; i++) {
      x[i] = r.next();
      y[i] = 0.02 + 0.42 * math.pow(r.next(), 1.3);
      size[i] = 0.5 + 1.1 * math.pow(r.next(), 3);
      k[i] = 1 + (r.next() * 5).floorToDouble();
      p[i] = r.next() * FireflyMotion.tau;
    }
  }

  static const n = FireflyMotion.stars;
  static final field = FireflyStars._();
  final x = Float64List(n),
      y = Float64List(n),
      size = Float64List(n),
      k = Float64List(n),
      p = Float64List(n);

  /// The far tree line's crowns, drawn from a fixed seed.
  static final treeLine = () {
    final r = FireflyRandom(77);
    return Float64List.fromList([for (var i = 0; i < 400; i++) r.next()]);
  }();
}
