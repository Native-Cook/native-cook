import 'dart:math' as math;
import 'dart:typed_data';

// Dice Roll Picker — 3D math and the analytic tumble (Swift's DiceRollPickerMath). World: x right,
// y away from the player across the table, z up; the felt is the plane z = 0, the table's centre
// the origin, units in points. A die is a rounded cube: an inner cube of half size half − round
// dilated by round. Its orientation is a row-major 3×3 matrix whose columns are its local axes.
// Faces: +Z 1, −Z 6, +X 3, −X 4, +Y 2, −Y 5.

/// A row-major 3×3 rotation.
class DiceMat {
  DiceMat(this.e);
  DiceMat.identity()
    : e = Float64List.fromList(const [1, 0, 0, 0, 1, 0, 0, 0, 1]);

  final Float64List e;

  double operator [](int i) => e[i];

  DiceMat operator *(DiceMat b) {
    final r = Float64List(9), a = e, f = b.e;
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        r[i * 3 + j] =
            a[i * 3] * f[j] + a[i * 3 + 1] * f[3 + j] + a[i * 3 + 2] * f[6 + j];
      }
    }
    return DiceMat(r);
  }

  DiceMat get transposed => DiceMat(
    Float64List.fromList([
      e[0],
      e[3],
      e[6],
      e[1],
      e[4],
      e[7],
      e[2],
      e[5],
      e[8],
    ]),
  );
}

/// A die's pose: orientation, table position, hop height (above its support).
class DicePose {
  const DicePose(this.m, this.x, this.y, this.hop);
  final DiceMat m;
  final double x, y, hop;
}

/// A throw from (r0, p0, starting hop h0) to (r1, p1), [k] whole turns, the far rim at [rimY].
class DiceThrow {
  const DiceThrow({
    required this.r1,
    required this.p0x,
    required this.p0y,
    required this.p1x,
    required this.p1y,
    required this.h0,
    required this.k,
    required this.wx,
    required this.wy,
    required this.ax,
    required this.ay,
    required this.az,
    required this.phi,
    required this.rimY,
  });
  final DiceMat r1;
  final double p0x, p0y, p1x, p1y, h0, k, wx, wy, ax, ay, az, phi, rimY;
}

abstract final class DiceMath {
  static const edge = 66.0;
  static const half = edge / 2;
  static const round = edge * .15;
  static const inner = half - round;

  static const elev = 60 * math.pi / 180;
  static final sinE = math.sin(elev), cosE = math.cos(elev);
  static const camD = 1100.0;

  /// Unit vector from a point to the light (up, left, far).
  static const lx = -.33, ly = .42, lz = .845;

  static const tableX0 = -170.0,
      tableX1 = 170.0,
      tableY0 = -130.0,
      tableY1 = 175.0;
  static const tableRim = 16.0, tableWall = 16.0;
  static const throwEnd = 2.2;

  static double clamp(double v, double a, double b) =>
      v < a ? a : (v > b ? b : v);
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double seg(double t, double a, double b) =>
      clamp((t - a) / (b - a), 0, 1);
  static double easeOut(double x) => 1 - (1 - x) * (1 - x) * (1 - x);

  static double easeInOut(double x) {
    if (x < .5) return 4 * x * x * x;
    final y = -2 * x + 2;
    return 1 - y * y * y / 2;
  }

  /// A seeded value in [0, 1).
  static double hash(double i) {
    final s = math.sin(i * 12.9898 + 78.233) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// Rotation about a unit axis by an angle (radians).
  static DiceMat axisAngle(double x, double y, double z, double ang) {
    final c = math.cos(ang), s = math.sin(ang), t = 1 - c;
    return DiceMat(
      Float64List.fromList([
        t * x * x + c, t * x * y - s * z, t * x * z + s * y, //
        t * x * y + s * z, t * y * y + c, t * y * z - s * x, //
        t * x * z - s * y, t * y * z + s * x, t * z * z + c,
      ]),
    );
  }

  /// The axis and angle of a rotation matrix (robust near 0 and π).
  static (double, double, double, double) toAxisAngle(DiceMat m) {
    final cosA = clamp((m[0] + m[4] + m[8] - 1) / 2, -1, 1);
    final ang = math.acos(cosA);
    if (ang < 1e-4) return (0, 0, 1, 0);
    if (math.pi - ang < 1e-3) {
      final xx = math.sqrt(math.max(0, (m[0] + 1) / 2));
      final yy = math.sqrt(math.max(0, (m[4] + 1) / 2));
      final zz = math.sqrt(math.max(0, (m[8] + 1) / 2));
      if (xx >= yy && xx >= zz)
        return (xx, m[1] / (2 * xx), m[2] / (2 * xx), ang);
      if (yy >= zz) return (m[1] / (2 * yy), yy, m[5] / (2 * yy), ang);
      return (m[2] / (2 * zz), m[5] / (2 * zz), zz, ang);
    }
    final s = 2 * math.sin(ang);
    return ((m[7] - m[5]) / s, (m[2] - m[6]) / s, (m[3] - m[1]) / s, ang);
  }

  /// Orientation showing [face] on top, turned by [yaw] (radians) about the vertical.
  static DiceMat faceUp(int face, double yaw) {
    const h = math.pi / 2;
    final base = switch (face) {
      1 => DiceMat.identity(),
      6 => axisAngle(1, 0, 0, math.pi),
      3 => axisAngle(0, 1, 0, -h),
      4 => axisAngle(0, 1, 0, h),
      2 => axisAngle(1, 0, 0, h),
      _ => axisAngle(1, 0, 0, -h),
    };
    return axisAngle(0, 0, 1, yaw) * base;
  }

  /// The face on top of an orientation.
  static int topFace(DiceMat m) {
    const faces = [3, 2, 1], opposite = [4, 5, 6];
    var best = 0.0;
    var face = 1;
    for (var k = 0; k < 3; k++) {
      final z = m[6 + k];
      if (z.abs() > best) {
        best = z.abs();
        face = z > 0 ? faces[k] : opposite[k];
      }
    }
    return face;
  }

  /// The orientation nearest to [m] with a face flat on the table.
  static DiceMat snapFlat(DiceMat m) {
    var k = 0;
    for (var i = 1; i < 3; i++) {
      if (m[6 + i].abs() > m[6 + k].abs()) k = i;
    }
    final s = m[6 + k] > 0 ? 1.0 : -1.0;
    final nx = m[k] * s, ny = m[3 + k] * s, nz = m[6 + k] * s;
    final len = math.sqrt(ny * ny + nx * nx);
    if (len < 1e-5) return m;
    final ang = math.acos(clamp(nz, -1, 1));
    return axisAngle(ny / len, -nx / len, 0, ang) * m;
  }

  /// Height of the centre above the felt when the die rests on its lowest point.
  static double support(DiceMat m) =>
      (m[6].abs() + m[7].abs() + m[8].abs()) * inner + round;

  /// Screen x of a world point.
  static double px(double cx, double x, double y, double z) =>
      cx + x * camD / (camD + y * cosE - z * sinE);

  /// Screen y of a world point.
  static double py(double cy, double x, double y, double z) =>
      cy - (y * sinE + z * cosE) * camD / (camD + y * cosE - z * sinE);

  /// The perspective scale at a world point.
  static double ps(double y, double z) => camD / (camD + y * cosE - z * sinE);

  /// Table-plane point under a screen point at height z (inverse of the projection).
  static (double, double) unproject(
    double cx,
    double cy,
    double sx,
    double sy,
    double z,
  ) {
    final k = (cy - sy) / camD;
    final y = (k * (camD - z * sinE) - z * cosE) / (sinE - k * cosE);
    final dc = camD + y * cosE - z * sinE;
    return ((sx - cx) * dc / camD, y);
  }

  static DiceThrow makeThrow(
    DiceMat r0,
    DiceMat r1,
    double p0x,
    double p0y,
    double p1x,
    double p1y, {
    required double h0,
    required double k,
    required double rimY,
  }) {
    final (ax, ay, az, phi) = toAxisAngle(r1.transposed * r0);
    final dx = p1x - p0x, dy = rimY - p0y;
    final h = math.sqrt(dx * dx + dy * dy);
    final l = h == 0 ? 1.0 : h;
    return DiceThrow(
      r1: r1,
      p0x: p0x,
      p0y: p0y,
      p1x: p1x,
      p1y: p1y,
      h0: h0,
      k: k,
      wx: dy / l,
      wy: -dx / l,
      ax: ax,
      ay: ay,
      az: az,
      phi: phi,
      rimY: rimY,
    );
  }

  static double _hopArc(double u, double a, double b, double h0, double peak) {
    final x = seg(u, a, b);
    return h0 * (1 - x) + 4 * peak * x * (1 - x);
  }

  static DicePose throwPose(DiceThrow th, double s) {
    // Spread sideways in flight, away from the table's centre line, so two dice don't touch.
    final side = th.p1x >= 0 ? 1.0 : -1.0;
    final landX = mix(th.p0x, th.p1x, .55) + side * 10,
        landY = mix(th.p0y, th.rimY, .7);
    final rimX = mix(th.p0x, th.p1x, .8) + side * 20, rimY = th.rimY;
    double x, y;
    if (s < .55) {
      final u = s / .55;
      x = mix(th.p0x, landX, u);
      y = mix(th.p0y, landY, u);
    } else if (s < .85) {
      final u = (s - .55) / .3;
      x = mix(landX, rimX, u);
      y = mix(landY, rimY, u);
    } else {
      final u = easeOut(seg(s, .85, 1.8));
      x = mix(rimX, th.p1x, u);
      y = mix(rimY, th.p1y, u);
    }
    var hop = 0.0;
    if (s < .55) {
      hop = _hopArc(s, 0, .55, th.h0, 96);
    } else if (s < 1.0) {
      hop = _hopArc(s, .55, 1.0, 0, 34);
    } else if (s < 1.28) {
      hop = _hopArc(s, 1.0, 1.28, 0, 10);
    }
    final e = easeOut(seg(s, 0, 1.85));
    var m =
        axisAngle(th.wx, th.wy, 0, 2 * math.pi * th.k * (1 - e)) *
        th.r1 *
        axisAngle(th.ax, th.ay, th.az, th.phi * (1 - e));
    if (s > 1.85) {
      // Rock on the face after the spin: two damped wobbles about the roll axis.
      final r = s - 1.85;
      final d = 1 - seg(r, 0, throwEnd - 1.85);
      final rock = .11 * math.sin(2 * math.pi * r / .2) * d * d;
      m = axisAngle(th.wx, th.wy, 0, rock) * m;
    }
    return DicePose(m, x, y, hop);
  }

  /// A slide home from (r1, p1) to (r0, p0): tips over as it turns, small hop.
  static DicePose slidePose(
    DiceMat r1,
    DiceMat r0,
    double p1x,
    double p1y,
    double p0x,
    double p0y,
    double u,
  ) {
    final e = easeInOut(clamp(u, 0, 1));
    final (bx, by, bz, psi) = toAxisAngle(r0.transposed * r1);
    return DicePose(
      r0 * axisAngle(bx, by, bz, psi * (1 - e)),
      mix(p1x, p0x, e),
      mix(p1y, p0y, e),
      8 * math.sin(math.pi * e),
    );
  }
}
