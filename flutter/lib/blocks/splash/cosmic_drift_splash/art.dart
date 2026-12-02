import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// Everything the splash draws that is not tied to a frame (Swift's `CosmicDriftSplashArt`): the
/// glossy sphere sprites (shaded pixel by pixel once, then blurred into depth-of-field levels),
/// the seeded scene (spheres, dust streaks, stars) and the Orrery mark's geometry.
abstract final class CosmicArt {
  // MARK: sprites

  /// Sphere diameter inside a sprite, in pixels, and the sprite's side: 2.1 diameters.
  static const diameter = 168;
  static const side = 352;
  static const spriteSpan = side / diameter;

  /// Blur of each level, as a fraction of the sphere's diameter (Gaussian sigma).
  static const blurLevels = [0.0, .02, .04, .07, .11, .17];

  /// Ember with a teal cap, cream, teal with a cream band, dusty blue, ochre with a teal cap, charcoal.
  static const palettes = [
    CosmicPalette(0xD5532F, 0x2A0A07, 0x4DBDB5, 0x6FD8CE, .64, 1, .55),
    CosmicPalette(0xE8DEC6, 0x2B2720, 0xE8DEC6, 0xF3C48E, 2, 0, .35),
    CosmicPalette(0x2F8E89, 0x051817, 0xE6D9BC, 0xA6E8DA, .72, .95, .4),
    CosmicPalette(0x5D7894, 0x0C131C, 0x5D7894, 0xF2A46C, 2, 0, .38),
    CosmicPalette(0xCB972F, 0x281805, 0x3FA19C, 0x7FD9D1, .68, 1, .45),
    CosmicPalette(0x5E6364, 0x0A0B0C, 0x5E6364, 0xAACCCE, 2, 0, .42),
  ];

  static double fract(double v) => v - v.floorToDouble();
  static double hashXY(double x, double y) =>
      fract(math.sin(x * 127.1 + y * 311.7) * 43758.5453);
  static double hash(int i, int k) => hashXY(i * 1.618 + .37, k * 2.71 + .11);
  static double smoothstep(double a, double b, double x) {
    final u = math.min(1.0, math.max(0.0, (x - a) / (b - a)));
    return u * u * (3 - 2 * u);
  }

  static double noise(double x, double y) {
    final ix = x.floorToDouble(), iy = y.floorToDouble();
    final fx = x - ix, fy = y - iy;
    final ux = fx * fx * (3 - 2 * fx), uy = fy * fy * (3 - 2 * fy);
    final a = hashXY(ix, iy), b = hashXY(ix + 1, iy);
    final c = hashXY(ix, iy + 1), d = hashXY(ix + 1, iy + 1);
    return (a + (b - a) * ux) * (1 - uy) + (c + (d - c) * ux) * uy;
  }

  /// One sphere shaded per pixel: soft key light from the upper left, a tight specular spot and a
  /// broad sheen, a coloured rim light on the upper right, a tilted colour cap, grain and glints.
  /// Premultiplied RGBA, [side] × [side].
  static Uint8List shade(CosmicPalette p, int index) {
    final out = Uint8List(side * side * 4);
    const r = diameter / 2, c = side / 2;
    final light = _norm(-.55, -.68, .48);
    final half = _norm(light[0], light[1], light[2] + 1);
    final axis = _norm(.45, -.75, .48);
    const rimX = .95, rimY = -.31;
    final lo = (c - r - 2).toInt(), hi = (c + r + 2).toInt();
    final seed = index.toDouble();
    final base = _v(p.base),
        deep = _v(p.deep),
        band = _v(p.band),
        rim = _v(p.rim);
    for (var py = lo; py < hi; py++) {
      for (var px = lo; px < hi; px++) {
        final x = (px + .5 - c) / r, y = (py + .5 - c) / r;
        final d2 = x * x + y * y;
        final len0 = math.sqrt(d2);
        final alpha = math.min(1.0, math.max(0.0, r * (1 - len0) + .5));
        if (alpha <= 0) continue;
        final z = math.sqrt(math.max(0.0, 1 - d2));
        final nd = math.max(1.0, len0);
        final nx = x / nd, ny = y / nd, nz = z / nd;
        final diff = smoothstep(
          -.28,
          1.0,
          nx * light[0] + ny * light[1] + nz * light[2],
        );
        final cap =
            smoothstep(
              p.bandFrom - .12,
              p.bandFrom + .12,
              nx * axis[0] + ny * axis[1] + nz * axis[2],
            ) *
            p.bandStrength;
        final grain =
            .6 * noise(x * 5 + seed * 7, y * 5) +
            .4 * noise(x * 11, y * 11 + seed * 3);
        final g = .9 + .12 * grain;
        final pd = math.pow(diff, .9);
        final nh = math.max(0.0, nx * half[0] + ny * half[1] + nz * half[2]);
        final spec =
            math.pow(nh, 46).toDouble() * .65 +
            math.pow(nh, 9).toDouble() * .11;
        final edge = 1 - z;
        final len = math.max(1e-4, len0);
        final toward = (x * rimX + y * rimY) / len;
        final rimK =
            math.pow(edge, 2.6) * smoothstep(-.15, .9, toward) * p.rimStrength;
        final fill = math.pow(edge, 2) * smoothstep(.2, 1, y) * .12;
        final dim = (1 - .28 * math.pow(edge, 4) * (1 - diff)) * .86;
        final glint = hashXY(px * 1.37 + seed * 19, py * .91) > .9972
            ? .55 * (.3 + .7 * diff)
            : 0.0;
        const white = [1.0, .97, .92];
        final i = (py * side + px) * 4;
        for (var ch = 0; ch < 3; ch++) {
          final albedo = (base[ch] + (band[ch] - base[ch]) * cap) * g;
          var col = deep[ch] + (albedo - deep[ch]) * pd;
          col *= .82 + .36 * diff;
          col += white[ch] * spec;
          col += rim[ch] * rimK;
          col += albedo * fill;
          col *= dim;
          col += glint;
          out[i + ch] = (math.min(1.0, math.max(0.0, col)) * alpha * 255)
              .toInt();
        }
        out[i + 3] = (alpha * 255).toInt();
      }
    }
    return out;
  }

  static List<double> _norm(double x, double y, double z) {
    final l = math.sqrt(x * x + y * y + z * z);
    return [x / l, y / l, z / l];
  }

  static List<double> _v(int hex) => [
    ((hex >> 16) & 255) / 255,
    ((hex >> 8) & 255) / 255,
    (hex & 255) / 255,
  ];

  // MARK: scene

  static final spheres = List<CosmicSphere>.unmodifiable([
    for (var i = 0; i < 56; i++)
      CosmicSphere(
        i * .56 + hash(i, 1) * .4,
        i * 2.39996 + hash(i, 2) * .6,
        .75 + 1.5 * hash(i, 3),
        .45 + .35 * hash(i, 4),
        // Ember and teal a little more often.
        const [0, 0, 1, 2, 2, 3, 4, 5, 0, 1][(hash(i, 5) * 10).toInt() % 10],
      ),
  ]);

  /// Fourteen streaks of dust, 44 glints each, drifting with the spheres.
  static final specks = List<CosmicSpeck>.unmodifiable([
    for (var j = 0; j < 14; j++) ..._streak(j),
  ]);

  static List<CosmicSpeck> _streak(int j) {
    final zc = j * 2.2 + hash(j, 21) * 1.5;
    final ac = hash(j, 22) * 6.283, dc = .7 + 1.2 * hash(j, 23);
    final cx = dc * math.cos(ac), cy = dc * math.sin(ac);
    final tx = -math.sin(ac), ty = math.cos(ac);
    return [
      for (var k = 0; k < 44; k++) _speck(j * 44 + k, cx, cy, tx, ty, ac, zc),
    ];
  }

  static CosmicSpeck _speck(
    int s,
    double cx,
    double cy,
    double tx,
    double ty,
    double ac,
    double zc,
  ) {
    final u = hash(s, 24) * 2 - 1;
    final along = u * 1.2;
    final across = (hash(s, 25) - .5) * .16 * (1 - u.abs() * .5);
    return CosmicSpeck(
      cx + tx * along + math.cos(ac) * across,
      cy + ty * along + math.sin(ac) * across,
      zc + u * .6,
      .5 + hash(s, 26),
      (14 + (hash(s, 27) * 20).toInt()).toDouble(),
      hash(s, 28) * 6.283,
    );
  }

  static final stars = List<CosmicStar>.unmodifiable([
    for (var i = 0; i < 260; i++)
      CosmicStar(
        hash(i, 31),
        hash(i, 32),
        .35 + .75 * math.pow(hash(i, 33), 3),
        .22 + .7 * math.pow(hash(i, 34), 2),
        hash(i, 35) > .82,
        (4 + (hash(i, 36) * 9).toInt()).toDouble(),
        hash(i, 37) * 6.283,
        hash(i, 38) > .62,
      ),
  ]);

  // MARK: mark (in a 100-unit box; the planet sits at its centre)

  static const planetRadius = 17.0;
  static const stroke = 7.5;

  /// Inner and outer orbit: radius, start and end angle in degrees (y down, clockwise).
  static const orbits = [(30.0, 120.0, 330.0), (43.5, 160.0, 345.0)];
  static const moonAngle = 8.0, moonRadius = 5.5;

  /// The planet's offset from the mark's visual centre, in mark units.
  static const visualOffset = Offset(-1, 9);

  /// An orbit drawn from its middle outwards into [path]: [progress] 0 is nothing, 1 the whole arc.
  static void orbitPath(
    Path path,
    (double, double, double) orbit,
    double progress,
  ) {
    path.reset();
    if (progress <= .001) return;
    final (radius, from, to) = orbit;
    final mid = (from + to) / 2, half = (to - from) / 2 * progress;
    final a0 = (mid - half) * math.pi / 180, a1 = (mid + half) * math.pi / 180;
    final steps = math.max(2, (48 * progress).toInt());
    for (var s = 0; s <= steps; s++) {
      final a = a0 + (a1 - a0) * s / steps;
      final x = radius * math.cos(a), y = radius * math.sin(a);
      if (s == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
  }

  static const font = 'CosmicDriftSplashQuestrialRegular';
}

class CosmicPalette {
  const CosmicPalette(
    this.base,
    this.deep,
    this.band,
    this.rim,
    this.bandFrom,
    this.bandStrength,
    this.rimStrength,
  );
  final int base, deep, band, rim;
  final double bandFrom, bandStrength, rimStrength;
}

class CosmicSphere {
  const CosmicSphere(
    this.z,
    this.angle,
    this.distance,
    this.radius,
    this.palette,
  );
  final double z, angle, distance, radius;
  final int palette;
}

class CosmicSpeck {
  const CosmicSpeck(this.x, this.y, this.z, this.size, this.rate, this.phase);
  final double x, y, z, size, rate, phase;
}

class CosmicStar {
  const CosmicStar(
    this.u,
    this.v,
    this.size,
    this.brightness,
    this.blue,
    this.rate,
    this.phase,
    this.twinkles,
  );
  final double u, v, size, brightness;
  final bool blue;
  final double rate, phase;
  final bool twinkles;
}

/// The sprites, built once per app run (Swift's `CosmicDriftSplashSprites`): `sprites[palette][level]`.
abstract final class CosmicDriftSplashResources {
  static List<List<ui.Image>>? sprites;
  static Future<void>? _loading;
  static bool get ready => sprites != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    const side = CosmicArt.side;
    final out = <List<ui.Image>>[];
    for (var p = 0; p < CosmicArt.palettes.length; p++) {
      final pixels = CosmicArt.shade(CosmicArt.palettes[p], p);
      final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: side,
        height: side,
        pixelFormat: ui.PixelFormat.rgba8888,
      );
      final codec = await descriptor.instantiateCodec();
      final sharp = (await codec.getNextFrame()).image;
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      final levels = <ui.Image>[sharp];
      for (final level in CosmicArt.blurLevels.skip(1)) {
        final sigma = level * CosmicArt.diameter;
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawImage(
          sharp,
          Offset.zero,
          Paint()
            ..imageFilter = ui.ImageFilter.blur(
              sigmaX: sigma,
              sigmaY: sigma,
              tileMode: TileMode.decal,
            ),
        );
        final picture = recorder.endRecording();
        levels.add(await picture.toImage(side, side));
        picture.dispose();
      }
      out.add(levels);
    }
    sprites = out;
  }
}
