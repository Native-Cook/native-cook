import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

// The gallery's own look: monochrome in the system's light or dark appearance, with one gradient
// as the only colour (the same in the React Native, Swift and Kotlin apps). Blocks bring their
// colours with them and don't read any of this.

/// The colours of the app shell, behind a block that is opened alone.
abstract final class GalleryColors {
  static const background = Color(0xff0a0a0a);
  static const text = Color(0xfff5f5f5);
}

/// The one gradient: sunset to cyan.
const galleryGradient = <Color>[
  Color(0xffff6a3d),
  Color(0xffff2e93),
  Color(0xff7b5cff),
  Color(0xff2fd4ff),
];

class GalleryPalette {
  const GalleryPalette._({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.pressed,
    required this.ink,
    required this.secondary,
    required this.hairline,
    required this.outline,
    required this.field,
    required this.glow,
  });

  final Brightness brightness;
  final Color background;
  final Color surface;

  /// A row while a finger is on it.
  final Color pressed;
  final Color ink;
  final Color secondary;

  /// Separators and the edge of a grouped surface.
  final Color hairline;

  /// The outline of an unselected chip: a hairline that still reads on the background.
  final Color outline;

  /// The search field's fill.
  final Color field;

  /// The opacity of the gradient glow behind a large title.
  final double glow;

  static const light = GalleryPalette._(
    brightness: Brightness.light,
    background: Color(0xfffafafa),
    surface: Color(0xffffffff),
    pressed: Color(0xffefefef),
    ink: Color(0xff0a0a0a),
    secondary: Color(0xff6b6b6b),
    hairline: Color(0x14000000),
    outline: Color(0x24000000),
    field: Color(0x0d000000),
    glow: 0.16,
  );

  static const dark = GalleryPalette._(
    brightness: Brightness.dark,
    background: Color(0xff0a0a0a),
    surface: Color(0xff141414),
    pressed: Color(0xff222222),
    ink: Color(0xfff5f5f5),
    secondary: Color(0xff8e8e8e),
    hairline: Color(0x1affffff),
    outline: Color(0x29ffffff),
    field: Color(0x14ffffff),
    glow: 0.26,
  );

  static GalleryPalette of(BuildContext context) =>
      MediaQuery.platformBrightnessOf(context) == Brightness.dark
      ? dark
      : light;

  bool get isDark => brightness == Brightness.dark;

  SystemUiOverlayStyle get overlay =>
      isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark;
}

/// The system font: SF Pro on iOS (Text below 20 pt, Display from 20), the platform's elsewhere.
TextStyle galleryText(
  double size,
  Color color, {
  FontWeight weight = FontWeight.w400,
  double? spacing,
  double? height,
}) => TextStyle(
  fontFamily: defaultTargetPlatform == TargetPlatform.iOS
      ? (size >= 20 ? 'CupertinoSystemDisplay' : 'CupertinoSystemText')
      : null,
  fontSize: size,
  fontWeight: weight,
  color: color,
  letterSpacing: spacing,
  height: height,
  leadingDistribution: height == null ? null : TextLeadingDistribution.even,
  decoration: TextDecoration.none,
);

TextStyle galleryMono(double size, Color color) => TextStyle(
  fontFamily: defaultTargetPlatform == TargetPlatform.iOS
      ? 'Menlo'
      : 'monospace',
  fontFamilyFallback: const ['Menlo', 'monospace', 'Courier'],
  fontSize: size,
  color: color,
  decoration: TextDecoration.none,
);

/// A large title (34 pt bold) with the gradient glowing faintly behind it.
class GalleryLargeTitle extends StatelessWidget {
  const GalleryLargeTitle(this.text, {super.key, this.overline});

  final String text;

  /// A small line above the title (the parent category on a category screen).
  final String? overline;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: -24,
          top: overline == null ? -18 : 2,
          width: 250,
          height: 84,
          child: IgnorePointer(
            child: RepaintBoundary(
              child: ExcludeSemantics(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(
                    sigmaX: 26,
                    sigmaY: 26,
                    tileMode: TileMode.decal,
                  ),
                  child: Opacity(
                    opacity: palette.glow,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.all(Radius.circular(42)),
                        gradient: LinearGradient(
                          begin: Alignment(-1, -0.4),
                          end: Alignment(1, 0.4),
                          colors: galleryGradient,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (overline != null) ...[
              GalleryOverline(overline!),
              const SizedBox(height: 4),
            ],
            Semantics(
              header: true,
              child: Text(
                text,
                style: galleryText(
                  34,
                  palette.ink,
                  weight: FontWeight.w700,
                  spacing: -0.8,
                  height: 41 / 34,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class GalleryOverline extends StatelessWidget {
  const GalleryOverline(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: galleryText(
      12,
      GalleryPalette.of(context).secondary,
      weight: FontWeight.w600,
      spacing: 0.8,
    ),
  );
}

/// A chevron drawn as two strokes, so it is as crisp as SF Symbols' and needs no icon font.
class GalleryChevron extends StatelessWidget {
  const GalleryChevron({
    super.key,
    required this.color,
    this.turns = 0,
    this.size = 13,
  });

  final Color color;

  /// 0 points right, 0.25 down, 0.5 left.
  final double turns;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(painter: _ChevronPainter(color, turns)),
  );
}

class _ChevronPainter extends CustomPainter {
  _ChevronPainter(this.color, this.turns);

  final Color color;
  final double turns;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(turns * 2 * math.pi);
    final w = s * 0.28;
    final h = s * 0.5;
    canvas.drawPath(
      Path()
        ..moveTo(-w, -h)
        ..lineTo(w, 0)
        ..lineTo(-w, h),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.6, s * 0.13)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_ChevronPainter old) =>
      old.color != color || old.turns != turns;
}

/// The fill and outline of one row of an inset grouped surface. Rows are separate widgets (so long
/// lists stay lazy): the first rounds the top corners, the last the bottom ones, and every row but
/// the last draws an inset separator under itself.
class GroupedSegmentPainter extends CustomPainter {
  GroupedSegmentPainter({
    required this.fill,
    required this.line,
    required this.first,
    required this.last,
    this.radius = 14,
    this.inset = 16,
  });

  final Color fill;
  final Color line;
  final bool first;
  final bool last;
  final double radius;
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(radius);
    final rect = Offset.zero & size;
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        rect,
        topLeft: first ? r : Radius.zero,
        topRight: first ? r : Radius.zero,
        bottomLeft: last ? r : Radius.zero,
        bottomRight: last ? r : Radius.zero,
      ),
      Paint()..color = fill,
    );
    const half = 0.25;
    final x0 = half, x1 = size.width - half;
    final y0 = half, y1 = size.height - half;
    final rr = radius - half;
    final path = Path()..moveTo(x0, last ? y1 - rr : size.height);
    path.lineTo(x0, first ? y0 + rr : 0);
    if (first) {
      path
        ..arcToPoint(Offset(x0 + rr, y0), radius: Radius.circular(rr))
        ..lineTo(x1 - rr, y0)
        ..arcToPoint(Offset(x1, y0 + rr), radius: Radius.circular(rr));
    } else {
      path.moveTo(x1, 0);
    }
    path.lineTo(x1, last ? y1 - rr : size.height);
    if (last) {
      path
        ..arcToPoint(Offset(x1 - rr, y1), radius: Radius.circular(rr))
        ..lineTo(x0 + rr, y1)
        ..arcToPoint(Offset(x0, y1 - rr), radius: Radius.circular(rr));
    }
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    canvas.drawPath(path, stroke);
    if (!last) {
      canvas.drawLine(
        Offset(inset, size.height - half),
        Offset(size.width, size.height - half),
        stroke,
      );
    }
  }

  @override
  bool shouldRepaint(GroupedSegmentPainter old) =>
      old.fill != fill ||
      old.line != line ||
      old.first != first ||
      old.last != last ||
      old.radius != radius ||
      old.inset != inset;
}
