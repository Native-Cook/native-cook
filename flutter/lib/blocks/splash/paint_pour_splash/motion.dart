import 'dart:ui';

import '../../../shared/paint_kit.dart';

/// Numbers of Paint Pour Splash (Swift `PaintPourSplash`, `PaintPourSplashCopy`).
abstract final class PaintPourMotion {
  /// Two identical two-second cycles of the shader make the four-second loop.
  static const loop = 4.0;

  /// The photograph (708 x 1536), fitted to the screen's height and centred.
  static const imageWidth = 708.0, imageHeight = 1536.0;

  /// Design height the copy's baselines are measured on.
  static const designHeight = 852.0;

  /// Behind the photograph (the view's background colour).
  static final paper = rgb(0xE9E9EC);

  /// The wordmark: Archivo Expanded Black 120, tracking -8, right edge 16 pt in, baseline 400.
  static const wordSize = 120.0, wordTracking = -8.0, wordRight = 16.0;
  static const wordBaseline = 400.0;
  static final wordInk = rgb(0x16161A);

  /// The line under it: Inter Medium 16, right edge 28 pt in, baselines 432 and 452.
  static const lineSize = 16.0, lineRight = 28.0;
  static const lineBaselines = [432.0, 452.0];
  static const lines = ['Colour for', 'every wall.'];
  static final lineInk = rgb(0x55555E);

  static const word = 'Hue';
  static const label = 'Hue. Colour for every wall.';

  /// The shader's time for a moment of the loop.
  static double shaderTime(double t) => t % loop;

  /// Where the photograph sits for a screen of [size].
  static Rect imageRect(Size size) {
    final w = size.height * imageWidth / imageHeight;
    return Rect.fromLTWH((size.width - w) / 2, 0, w, size.height);
  }
}
