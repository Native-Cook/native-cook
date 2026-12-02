import 'dart:math' as math;
import 'dart:typed_data';

/// Jost Light, bundled (OFL, `assets/Jost-OFL.txt`).
const rgbGlitchHeadlineFamily = 'RgbGlitchHeadlineJostLight';

/// One burst of the loop.
typedef RgbGlitchHeadlineBurst = ({
  double start,
  double duration,
  double amount,
  int seed,
});

/// The loop and the touch timings, as Swift's `RgbGlitchHeadline` statics.
///
/// Loop = 4.8 s; the headline is clean and still outside the bursts (0.90–1.18 s at 0.7,
/// 2.05–2.21 s at 0.45, 3.30–3.74 s at 1.0). A burst is stepped every 40 ms from a seeded hash.
abstract final class RgbGlitchHeadlineMotion {
  static const loop = 4.8;
  static const List<RgbGlitchHeadlineBurst> bursts = [
    (start: .9, duration: .28, amount: .7, seed: 11),
    (start: 2.05, duration: .16, amount: .45, seed: 23),
    (start: 3.3, duration: .44, amount: 1.0, seed: 37),
  ];
  static const step = .04;
  static const tap = .3;
  static const tapAmount = .85;
  static const release = .25;
  static const releaseAmount = .7;
  static const jam = .35;
  static const idle = 2.0;
  static const pulse = 1.2;

  /// Where the middle of the headline sits, as a share of the screen's height.
  static const centre = .43;

  // The type: letter spacing and baseline to baseline in ems, the largest size, Jost's cap height.
  static const tracking = .06;
  static const leading = 1.02;
  static const maxSize = 78.0;
  static const capHeight = .70;
}

/// Where the headline sits on a screen: its lines, size and box.
class RgbGlitchHeadlineBlock {
  RgbGlitchHeadlineBlock({
    required this.size,
    required this.top,
    required this.bottom,
    required this.capHeight,
    required this.centreX,
    required this.centreY,
  });

  final double size;

  /// Top of the first line's capitals and the last baseline.
  final double top;
  final double bottom;
  final double capHeight;
  final double centreX;
  final double centreY;
}

/// One stepped frame of interference: horizontal bands of the headline knocked sideways, a red and
/// a cyan copy split apart, sometimes a shear, a band gone, and thin noise lines across. Mutable
/// and reused frame to frame.
class RgbGlitchHeadlineFrame {
  static const maxBands = 8;

  int bandCount = 0;
  final bandY0 = Float64List(maxBands);
  final bandY1 = Float64List(maxBands);
  final bandDx = Float64List(maxBands);
  final bandHidden = List<bool>.filled(maxBands, false);

  /// How far the red copy sits right of the white one (the cyan one as far left).
  double split = 0;

  /// The whole block's sideways jolt.
  double jolt = 0;

  /// Shear of the whole block (tan of the angle; positive leans the tops right).
  double shear = 0;

  int noiseCount = 0;
  final noiseY = Float64List(3);
  final noiseAlpha = Float64List(3);

  // The strips the block is cut into (see [strips]).
  int stripCount = 0;
  final stripY0 = Float64List(maxBands * 2 + 2);
  final stripY1 = Float64List(maxBands * 2 + 2);
  final stripDx = Float64List(maxBands * 2 + 2);
  final stripHidden = List<bool>.filled(maxBands * 2 + 2, false);
  final _edges = Float64List(maxBands * 2 + 2);

  void addBand(double y0, double y1, double dx, {bool hidden = false}) {
    if (bandCount >= maxBands) return;
    bandY0[bandCount] = y0;
    bandY1[bandCount] = y1;
    bandDx[bandCount] = dx;
    bandHidden[bandCount] = hidden;
    bandCount++;
  }

  /// Fills this frame for one step of a burst; [amount] 0…1 scales every offset.
  void make(int seed, int step, double amount, RgbGlitchHeadlineBlock block) {
    double r(int k) => random(seed * 7919 + step * 131 + k);
    final cap = block.capHeight;
    final height = block.bottom - block.top;
    bandCount = 0;
    final count = 2 + (r(0) * 4).floor();
    for (var i = 0; i < count; i++) {
      final centre = block.top + height * r(10 + i * 4);
      final h = cap * (.06 + .5 * r(11 + i * 4));
      final dx =
          (r(12 + i * 4) < .5 ? -1.0 : 1.0) *
          cap *
          (.08 + .42 * r(13 + i * 4)) *
          amount;
      addBand(centre - h / 2, centre + h / 2, dx);
    }
    if (r(30) < .3 * amount) bandHidden[0] = true;
    split = (r(32) < .5 ? -1.0 : 1.0) * cap * (.04 + .1 * r(31)) * amount;
    shear = r(33) < .22 * amount ? math.tan(10 * math.pi / 180) : 0;
    jolt = cap * .06 * (r(35) * 2 - 1) * amount;
    noiseCount = (r(36) * 3 * amount).floor();
    for (var j = 0; j < noiseCount; j++) {
      noiseY[j] = block.top - cap * .4 + (height + cap * .8) * r(40 + j);
      noiseAlpha[j] = .15 + .25 * r(44 + j);
    }
  }

  /// Cuts the block into horizontal strips at every band edge; a strip takes the offset of the
  /// last band that covers it (0 outside every band).
  void strips(double top, double bottom) {
    var n = 0;
    _edges[n++] = top;
    _edges[n++] = bottom;
    for (var b = 0; b < bandCount; b++) {
      _edges[n++] = bandY0[b].clamp(top, bottom);
      _edges[n++] = bandY1[b].clamp(top, bottom);
    }
    // Insertion sort: at most 18 edges, no allocation.
    for (var i = 1; i < n; i++) {
      final v = _edges[i];
      var j = i - 1;
      while (j >= 0 && _edges[j] > v) {
        _edges[j + 1] = _edges[j];
        j--;
      }
      _edges[j + 1] = v;
    }
    stripCount = 0;
    for (var i = 0; i < n - 1; i++) {
      if (_edges[i + 1] - _edges[i] <= .01) continue;
      final mid = (_edges[i] + _edges[i + 1]) / 2;
      var dx = 0.0;
      var hidden = false;
      for (var b = bandCount - 1; b >= 0; b--) {
        if (mid >= bandY0[b] && mid < bandY1[b]) {
          dx = bandDx[b];
          hidden = bandHidden[b];
          break;
        }
      }
      stripY0[stripCount] = _edges[i];
      stripY1[stripCount] = _edges[i + 1];
      stripDx[stripCount] = dx;
      stripHidden[stripCount] = hidden;
      stripCount++;
    }
  }

  /// A 32-bit integer hash mapped to 0..<1; the same in every stack.
  static double random(int n) {
    var x = n & 0xffffffff;
    x ^= x >> 16;
    x = (x * 0x7feb352d) & 0xffffffff;
    x ^= x >> 15;
    x = (x * 0x846ca68b) & 0xffffffff;
    x ^= x >> 16;
    return x / 4294967296;
  }
}
