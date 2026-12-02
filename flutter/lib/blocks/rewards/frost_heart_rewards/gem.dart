import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

/// A small mutable 3-vector, reused so the frame loop allocates nothing.
class FhrV3 {
  FhrV3([this.x = 0, this.y = 0, this.z = 0]);
  double x, y, z;

  FhrV3 set(double ax, double ay, double az) {
    x = ax;
    y = ay;
    z = az;
    return this;
  }

  FhrV3 rotX(double a) {
    final c = math.cos(a), s = math.sin(a), ny = y * c - z * s;
    z = y * s + z * c;
    y = ny;
    return this;
  }

  FhrV3 rotY(double a) {
    final c = math.cos(a), s = math.sin(a), nx = x * c + z * s;
    z = -x * s + z * c;
    x = nx;
    return this;
  }

  FhrV3 rotZ(double a) {
    final c = math.cos(a), s = math.sin(a), nx = x * c - y * s;
    y = x * s + y * c;
    x = nx;
    return this;
  }

  double get length => math.sqrt(x * x + y * y + z * z);
  FhrV3 normalize() {
    final l = math.max(1e-9, length);
    x /= l;
    y /= l;
    z /= l;
    return this;
  }

  double dot(FhrV3 o) => x * o.x + y * o.y + z * o.z;
}

/// The Blender-cut brilliant of `atelier-gem.json`: 24 convex sectors (two per display piece), each
/// bounded by the table, six exterior facets and two radial planes (FrostHeartRewardsGem).
class FrostHeartRewardsGem {
  FrostHeartRewardsGem(String json) {
    final root = jsonDecode(json) as Map<String, dynamic>;
    final pieces = root['pieces'] as List;
    final vertices = <List<List<double>>>[];
    for (var k = 0; k < 24; k++) {
      final p = pieces[k] as Map<String, dynamic>;
      final vs = [
        for (final v in p['vertices'] as List)
          [for (final c in v as List) (c as num).toDouble()],
      ];
      vertices.add(vs);
      final fs = p['faces'] as List;
      for (var j = 0; j < fs.length; j++) {
        final f = fs[j] as Map<String, dynamic>;
        final n = [for (final c in f['normal'] as List) (c as num).toDouble()];
        final off = (f['offset'] as num).toDouble();
        if (j == 0) {
          table = off;
        } else if (j <= 6) {
          final at = (k * 6 + j - 1) * 4;
          ext.setAll(at, [n[0], n[1], n[2], off]);
        } else if (j == 7) {
          rad.setAll(k * 4, [n[0], n[1], n[2], off]);
        }
        if (j == 1 && k.isEven) stars.add(FhrV3(n[0], n[1], n[2]));
      }
      if (k.isEven) {
        final c = (p['displayCentroid'] ?? p['centroid']) as List;
        pivots.add(
          FhrV3(
            (c[0] as num).toDouble(),
            (c[1] as num).toDouble(),
            (c[2] as num).toDouble(),
          ),
        );
      }
    }
    for (var c = 0; c < 4; c++) {
      rad[24 * 4 + c] = rad[c];
    }
    for (var g = 0; g < 12; g++) {
      final c = pivots[g];
      var radius = 0.0;
      List<double>? outer;
      var reach = -1.0;
      for (final v in [...vertices[g * 2], ...vertices[g * 2 + 1]]) {
        final dx = v[0] - c.x, dy = v[1] - c.y, dz = v[2] - c.z;
        radius = math.max(radius, math.sqrt(dx * dx + dy * dy + dz * dz));
        final h = math.sqrt(
          (v[0] - .15) * (v[0] - .15) + (v[1] + .1) * (v[1] + .1),
        );
        if (h > reach) {
          reach = h;
          outer = v;
        }
      }
      grp.setAll(g * 4, [c.x, c.y, c.z, radius]);
      portals.add((175 + outer![0] * 105, 278 - outer[1] * 105));
    }
  }

  /// Six exterior planes per sector, 25 radial planes (wrapped), 12 group spheres.
  final ext = Float32List(144 * 4);
  final rad = Float32List(25 * 4);
  final grp = Float32List(12 * 4);
  final pivots = <FhrV3>[];

  /// The first exterior facet's normal of each display piece (its crown star).
  final stars = <FhrV3>[];
  double table = .65;

  /// Outer tip of each display piece in screen points: the portals of the cut's core light.
  final portals = <(double, double)>[];

  final _v = FhrV3(), _off = FhrV3();

  /// Fills the 36 rows (3 per group) of L·p + t, the camera → piece-local transform.
  void transforms(
    double pitch,
    double yaw,
    double t,
    double display,
    Float32List out,
  ) {
    final assembled = FrostHeartRewardsMotion.assembled(t, display);
    for (var g = 0; g < 12; g++) {
      final c = pivots[g];
      final spread = FrostHeartRewardsMotion.spread(t, display, g);
      final spin = assembled
          ? 0.0
          : spread * (.055 + (g % 3) * .018) * (g.isEven ? 1 : -1);
      if (assembled) {
        _off.set(0, 0, 0);
      } else {
        _off.set(c.x * .9, c.y * .9, c.z * .42 + .04).normalize();
        final k = math.min(.16, math.max(-.025, spread) * .16);
        _off.set(_off.x * k, _off.y * k, _off.z * k);
      }
      for (var col = 0; col < 3; col++) {
        _v.set(col == 0 ? 1 : 0, col == 1 ? 1 : 0, col == 2 ? 1 : 0);
        _local(pitch, yaw, spin);
        out[(g * 3) * 4 + col] = _v.x;
        out[(g * 3 + 1) * 4 + col] = _v.y;
        out[(g * 3 + 2) * 4 + col] = _v.z;
      }
      // localVector(forward(v)) applies only the spin: t = c − spin⁻¹(off + c).
      _v
          .set(_off.x + c.x, _off.y + c.y, _off.z + c.z)
          .rotY(-spin)
          .rotZ(-spin * .4)
          .rotX(-spin * .6);
      out[(g * 3) * 4 + 3] = c.x - _v.x;
      out[(g * 3 + 1) * 4 + 3] = c.y - _v.y;
      out[(g * 3 + 2) * 4 + 3] = c.z - _v.z;
    }
  }

  void _local(double pitch, double yaw, double spin) =>
      _v.rotY(-yaw).rotX(-pitch).rotY(-spin).rotZ(-spin * .4).rotX(-spin * .6);
}
