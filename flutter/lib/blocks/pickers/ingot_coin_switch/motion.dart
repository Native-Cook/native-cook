import 'dart:math' as math;
import 'dart:typed_data';

/// One frame of the screen, whatever drives it (the loop, the finger or the way back to rest).
class IngotFrame {
  /// The ring's angle, radians.
  double phi = 0;

  /// The morph of each piece: 0 ingot, 1 coin.
  final m = Float64List(IngotCoinSwitchMotion.count);

  /// The switch's dark capsule: 0 on "Commodities", 1 on "Stocks" (a spring, it overshoots).
  double sel = 0;

  /// The copy crossfades from one mode (0 commodities, 1 stocks) to the other, [copyU] s after the tap.
  int copyFrom = 0, copyTo = 0;
  double copyU = 99;
  bool reduced = false;

  void clear() {
    phi = 0;
    m.fillRange(0, m.length, 0);
    sel = 0;
    copyFrom = copyTo = 0;
    copyU = 99;
    reduced = false;
  }

  void copyFromFrame(IngotFrame o) {
    phi = o.phi;
    m.setAll(0, o.m);
    sel = o.sel;
    copyFrom = o.copyFrom;
    copyTo = o.copyTo;
    copyU = o.copyU;
    reduced = o.reduced;
  }
}

/// The Swift `IngotCoinSwitchModel`: the 10 s timeline, the curves and the metal's shading.
abstract final class IngotCoinSwitchMotion {
  static const loop = 10.0;
  static const count = 10;
  static const styles = 5;
  static const ringR = 120.0;
  static const viewScale = .9;
  static const camD = 900.0;
  static const focal = 900.0;

  /// Outline points per ring.
  static const k = 48;

  static const switchOn = 2.4;
  static const switchOff = 6.4;
  static const morphLag = .1;
  static const morphDur = 1.1;
  static const waveDelay = .32;
  static const idleBeforeBack = 2.0;
  static const omega = math.pi / loop;
  static const home = math.pi;

  static const ingotHex = [0xD8B25A, 0xD9967F, 0xB8BCC7, 0x50525C, 0xC7A47E];
  static const coinHex = [0xA9A3B2, 0xE4B9AE, 0xECDCD6, 0x86A1C9, 0xC78E86];

  static const metals = ['Gold', 'Copper', 'Silver', 'Platinum', 'Palladium'];
  static const metalPrices = [
    r'$78.42 /g',
    r'$9.36 /kg',
    r'$1.04 /g',
    r'$33.90 /g',
    r'$35.12 /g',
  ];
  static const metalMoves = ['+1.2%', '+0.8%', '+2.1%', '+0.4%', '+1.7%'];
  static const tickers = ['HLDN', 'NWG', 'ORF', 'VLA', 'QRY'];
  static const marks = ['H', 'N', 'O', 'V', 'Q'];
  static const stockPrices = [
    r'$42.18',
    r'$118.60',
    r'$27.35',
    r'$64.02',
    r'$211.40',
  ];
  static const stockMoves = ['+2.4%', '+0.9%', '+1.6%', '+3.1%', '+0.6%'];

  static const ingotA = 40.0;
  static const ingotB = 108.0;
  static const coinR = 78.0;

  /// The four rings of a body, (z, scale x, scale y), for the ingot and the coin.
  static const ingotRings = [
    (22.0, .80, .91),
    (-17.0, 1.0, 1.0),
    (-21.0, 1.0, 1.0),
    (-22.0, .97, .98),
  ];
  static const coinRings = [
    (7.5, .94, .94),
    (5.0, 1.0, 1.0),
    (-5.0, 1.0, 1.0),
    (-7.5, .94, .94),
  ];

  static const capStops = [0.0, .125, .25, .375, .5, .625, .75, .875, 1.0];

  static const selResponse = .42;
  static const selDamping = .78;

  static double clamp01(double x) => math.min(math.max(x, 0), 1);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double t) => a + (b - a) * t;
  static double easeOut(double x) {
    final u = 1 - x;
    return 1 - u * u * u;
  }

  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
  static double smooth(double a, double b, double x) {
    final t = clamp01((x - a) / (b - a));
    return t * t * (3 - 2 * t);
  }

  /// An angle wrapped into -pi...pi.
  static double wrap(double a) {
    var x = a.remainder(2 * math.pi);
    if (x > math.pi) x -= 2 * math.pi;
    if (x < -math.pi) x += 2 * math.pi;
    return x;
  }

  /// A damped spring from [x0] (velocity [v0]) to [target], [tau] seconds in.
  static double spring(
    double tau, {
    required double x0,
    required double v0,
    required double target,
    double response = selResponse,
    double damping = selDamping,
  }) {
    if (tau <= 0) return x0;
    final z = math.min(damping, .999);
    final w0 = 2 * math.pi / response;
    final wd = w0 * math.sqrt(1 - z * z);
    final a = x0 - target;
    final b = (v0 + z * w0 * a) / wd;
    return target +
        math.exp(-z * w0 * tau) *
            (a * math.cos(wd * tau) + b * math.sin(wd * tau));
  }

  static double theta(int i, double phi) => phi + 2 * math.pi * i / count;

  /// The delay of piece [i] in the morph wave, from where it stands on the ring.
  static double delay(int i, double phi) =>
      waveDelay * wrap(theta(i, phi)).abs() / math.pi;

  static double morph(
    double u, {
    required double delay,
    required double from,
    required double to,
    double duration = morphDur,
  }) => from + (to - from) * easeInOut(seg(u, delay, delay + duration));

  /// The self-playing loop at [t] into [f].
  static void autoFrame(double t, IngotFrame f) {
    f.clear();
    f.phi = omega * t;
    const on = switchOn + morphLag, off = switchOff + morphLag;
    for (var i = 0; i < count; i++) {
      final up = morph(t - on, delay: delay(i, omega * on), from: 0, to: 1);
      final down = morph(t - off, delay: delay(i, omega * off), from: 0, to: 1);
      f.m[i] = up - down;
    }
    if (t < switchOn) {
      f.sel = 0;
    } else if (t < switchOff) {
      f.sel = spring(t - switchOn, x0: 0, v0: 0, target: 1);
      f.copyFrom = 0;
      f.copyTo = 1;
      f.copyU = t - switchOn;
    } else {
      final x0 = spring(switchOff - switchOn, x0: 0, v0: 0, target: 1);
      f.sel = spring(t - switchOff, x0: x0, v0: 0, target: 0);
      f.copyFrom = 1;
      f.copyTo = 0;
      f.copyU = t - switchOff;
    }
  }

  /// Opacity of the outgoing copy.
  static double copyOut(double u) => 1 - easeOut(seg(u, 0, .15));

  /// Opacity of the incoming copy (it rises `6 * (1 - inn)` points).
  static double copyIn(double u) => easeOut(seg(u, .12, .35));

  /// The piece nearest the front.
  static int frontIndex(IngotFrame f) {
    const slot = 2 * math.pi / count;
    final x = -f.phi / slot;
    var i = x.round() % count;
    if (i < 0) i += count;
    return i;
  }

  /// How much the front piece's ticker label shows (it fades at each change).
  static double frontAlpha(IngotFrame f) {
    const slot = 2 * math.pi / count;
    final x = -f.phi / slot;
    final frac = (x + .5) - (x + .5).floorToDouble();
    final edge = clamp01(math.min(frac, 1 - frac) / .07);
    final swap = clamp01((f.m[frontIndex(f)] - .5).abs() * 5);
    return f.reduced ? swap : math.min(edge, swap);
  }

  static double meanMorph(IngotFrame f) {
    var s = 0.0;
    for (var i = 0; i < count; i++) {
      s += f.m[i];
    }
    return s / count;
  }
}
