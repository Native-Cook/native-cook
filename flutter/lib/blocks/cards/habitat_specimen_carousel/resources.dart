import 'dart:async';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

const _dir = 'lib/blocks/cards/habitat_specimen_carousel';
const hscArtNames = ['charizard', 'blastoise', 'bulbasaur'];

/// The shaders, the three cut-out creatures and the normal map baked from each one's alpha.
abstract final class HabitatSpecimenCarouselResources {
  static ui.FragmentProgram? environment, creature, signature, affection, mote;
  static final arts = <ui.Image>[];
  static final normals = <ui.Image>[];
  static Future<void>? _loading;
  static bool get ready => mote != null && normals.length == 3;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    environment = await ui.FragmentProgram.fromAsset(
      '$_dir/habitat_environment.frag',
    );
    creature = await ui.FragmentProgram.fromAsset(
      '$_dir/habitat_creature.frag',
    );
    signature = await ui.FragmentProgram.fromAsset(
      '$_dir/habitat_signature.frag',
    );
    affection = await ui.FragmentProgram.fromAsset(
      '$_dir/habitat_affection.frag',
    );
    final images = <ui.Image>[];
    final alphas = <Uint8List>[];
    for (final name in hscArtNames) {
      final data = await rootBundle.load('$_dir/assets/$name.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final image = (await codec.getNextFrame()).image;
      images.add(image);
      final rgba = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      alphas.add(
        _halfAlpha(rgba.buffer.asUint8List(), image.width, image.height),
      );
    }
    final side = images.first.width ~/ 2;
    final baked = await Isolate.run(
      () => [for (final a in alphas) bakeNormals(a, side, side)],
    );
    final maps = <ui.Image>[];
    for (final pixels in baked) {
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
        pixels,
        side,
        side,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      maps.add(await done.future);
    }
    arts
      ..clear()
      ..addAll(images);
    normals
      ..clear()
      ..addAll(maps);
    mote = await ui.FragmentProgram.fromAsset('$_dir/habitat_mote.frag');
  }
}

/// The alpha at half resolution (2 x 2 averages), as 0..255.
Uint8List _halfAlpha(Uint8List rgba, int width, int height) {
  final w = width ~/ 2, h = height ~/ 2;
  final out = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var sum = 0;
      for (var dy = 0; dy < 2; dy++) {
        for (var dx = 0; dx < 2; dx++) {
          sum += rgba[((y * 2 + dy) * width + x * 2 + dx) * 4 + 3];
        }
      }
      out[y * w + x] = sum ~/ 4;
    }
  }
  return out;
}

/// A normal map baked once from the art's alpha (the Kotlin twin's bakeNormals, at half the art's
/// resolution): a wide blur gives the body its dome, a near one keeps limbs and edges crisp; the
/// gradient of the two is the surface's slope. RGBA bytes.
Uint8List bakeNormals(Uint8List alpha8, int width, int height) {
  final n = width * height;
  final alpha = Float32List(n);
  for (var i = 0; i < n; i++) {
    alpha[i] = alpha8[i] / 255;
  }
  final wide = _blur(alpha, width, height, 8);
  final near = _blur(alpha, width, height, 2.5);
  double at(Float32List a, int x, int y) =>
      x < 0 || y < 0 || x >= width || y >= height ? 0 : a[y * width + x];
  const depth = 7.0;
  final out = Uint8List(n * 4);
  int c(double v) => (v.clamp(0.0, 1.0) * 255 + .5).toInt();
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final o = (y * width + x) * 4;
      out[o + 3] = 255;
      if (alpha[y * width + x] < .01) {
        out[o] = c(.5);
        out[o + 1] = c(.5);
        out[o + 2] = 255;
        continue;
      }
      // One pixel here is two of the art, as the Kotlin twin's +-2 sample.
      final hx =
          (at(wide, x + 1, y) - at(wide, x - 1, y)) * .65 +
          (at(near, x + 1, y) - at(near, x - 1, y)) * .35;
      final hy =
          (at(wide, x, y + 1) - at(wide, x, y - 1)) * .65 +
          (at(near, x, y + 1) - at(near, x, y - 1)) * .35;
      final nx = -hx * depth, ny = -hy * depth;
      final inv = 1 / math.sqrt(nx * nx + ny * ny + 1);
      out[o] = c(nx * inv * .5 + .5);
      out[o + 1] = c(ny * inv * .5 + .5);
      out[o + 2] = c(inv * .5 + .5);
    }
  }
  return out;
}

/// Separable Gaussian with transparent edges.
Float32List _blur(Float32List source, int width, int height, double sigma) {
  final radius = (sigma * 3).toInt();
  final kernel = Float32List(radius * 2 + 1);
  var total = 0.0;
  for (var i = 0; i < kernel.length; i++) {
    kernel[i] = math.exp(-((i - radius) * (i - radius)) / (2 * sigma * sigma));
    total += kernel[i];
  }
  for (var i = 0; i < kernel.length; i++) {
    kernel[i] /= total;
  }
  final pass = Float32List(width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      for (var k = -radius; k <= radius; k++) {
        final xx = x + k;
        if (xx >= 0 && xx < width)
          sum += source[y * width + xx] * kernel[k + radius];
      }
      pass[y * width + x] = sum;
    }
  }
  final out = Float32List(width * height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      for (var k = -radius; k <= radius; k++) {
        final yy = y + k;
        if (yy >= 0 && yy < height)
          sum += pass[yy * width + x] * kernel[k + radius];
      }
      out[y * width + x] = sum;
    }
  }
  return out;
}
