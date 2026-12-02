import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../shared/paint_kit.dart';
import 'layout.dart';
import 'motion.dart';
import 'theme.dart';

/// The three app icons, loaded once. Tests call `await tester.runAsync(PpiResources.load)`.
abstract final class PpiResources {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == 3;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final name in const ['notes', 'chat', 'doc']) {
      final data = await rootBundle.load(
        'lib/blocks/inputs/paste_places_import/assets/icon-$name.png',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[name] = (await codec.getNextFrame()).image;
    }
  }
}

/// What one frame shows. The State writes it in its tick and bumps [revision] when it changed.
class PpiFrame {
  double time = 0;
  double pastePress = 0, startPress = 0, closePress = 0;
  int draftCount = 0;
  double draftFill = 0;
  final revision = ValueNotifier<int>(0);

  bool set({
    required double time,
    required double paste,
    required double start,
    required double close,
    required int draftCount,
    required double draftFill,
  }) {
    if (time == this.time &&
        paste == pastePress &&
        start == startPress &&
        close == closePress &&
        draftCount == this.draftCount &&
        draftFill == this.draftFill) {
      return false;
    }
    this.time = time;
    pastePress = paste;
    startPress = start;
    closePress = close;
    this.draftCount = draftCount;
    this.draftFill = draftFill;
    revision.value++;
    return true;
  }
}

/// The text area's paper as images, made once per layout: the note as the first fold begins, the empty
/// area (the loop's first frame) and the map (`PastePlacesImportFaces.swift`).
class PpiFaces {
  PpiFaces(this.layout, this.dpr) {
    final card = layout.cardRect;
    ui.Image bake(void Function(Canvas canvas) draw) {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(dpr);
      draw(canvas);
      final picture = recorder.endRecording();
      final image = picture.toImageSync(
        (card.width * dpr).ceil(),
        (card.height * dpr).ceil(),
      );
      picture.dispose();
      return image;
    }

    void face(Canvas canvas, double time) {
      canvas.translate(-card.left, -card.top);
      drawCardFace(canvas, layout, time, 0, false);
    }

    note = bake((c) => face(c, PpiMotion.foldClose.$1));
    rest = bake((c) => face(c, 0));
    map = bake((c) => drawMap(c, layout.unit));
  }

  final PpiLayout layout;
  final double dpr;
  late final ui.Image note, rest, map;

  void dispose() {
    note.dispose();
    rest.dispose();
    map.dispose();
  }
}

final _fill = Paint()..isAntiAlias = true;
final _stroke = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
final _image = Paint()..filterQuality = FilterQuality.medium;

void _text(
  Canvas canvas,
  String text,
  TextStyle style,
  double x,
  double baseline, {
  double anchor = 0,
}) {
  if (text.isEmpty) return;
  paintBaseline(canvas, textPainter(text, style), x, baseline, anchor: anchor);
}

/// A type-sheet word: [size] in pt at 402 pt wide, [left] and [baseline] in reference px.
void _run(
  Canvas canvas,
  PpiLayout l,
  String text,
  double size,
  double tracking,
  Color color,
  double baseline,
  double left, {
  bool extra = false,
}) {
  _text(
    canvas,
    text,
    ppiText(
      size * l.pointScale,
      color,
      tracking: tracking * l.pointScale,
      extra: extra,
    ),
    l.px(left),
    l.y(baseline),
  );
}

/// The text area as paper: the card, the scan line, the placeholder, the note and the paste control
/// (`PastePlacesImportCardFace.swift`), in view coordinates.
void drawCardFace(
  Canvas canvas,
  PpiLayout l,
  double time,
  double pastePress,
  bool hasDraft,
) {
  final card = l.cardRect;
  final radius = l.px(PpiTheme.cardRadius);
  final rrect = RRect.fromRectXY(card, radius, radius);
  _fill
    ..shader = null
    ..color = PpiTheme.white;
  canvas.drawRRect(rrect, _fill);
  final hair = l.px(PpiTheme.hairline);
  final border = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = hair
    ..color = PpiTheme.cardBorder;
  canvas.drawRRect(rrect.deflate(hair / 2), border);

  // The scan line and its trail.
  final (progress, scanOpacity) = PpiMotion.scan(time);
  if (scanOpacity > 0) {
    final scanY = l.y(
      PpiMotion.lerp(PpiTheme.scanTop, PpiTheme.scanBottom, progress),
    );
    final trail = l.px(PpiTheme.scanTrail);
    final stroke = l.px(PpiTheme.scanStroke);
    canvas.save();
    canvas.clipRRect(rrect);
    paintGroup(canvas, card, scanOpacity, () {
      final band = Rect.fromLTWH(
        card.left,
        scanY - trail,
        card.width,
        trail + stroke,
      );
      canvas.drawRect(
        band,
        Paint()
          ..shader = ui.Gradient.linear(band.topLeft, band.bottomLeft, [
            PpiTheme.detect.withValues(alpha: 0),
            PpiTheme.detect.withValues(alpha: .12),
          ]),
      );
      canvas.drawRect(
        Rect.fromLTWH(card.left, scanY - trail + trail, card.width, stroke),
        Paint()..color = PpiTheme.detect.withValues(alpha: .7),
      );
    });
    canvas.restore();
  }

  // Placeholder.
  final placeholder = hasDraft ? 0.0 : PpiMotion.placeholder(time);
  if (placeholder > 0) {
    final top = l.y(PpiTheme.placeholderBaseline) - 40 * l.unit;
    paintGroup(
      canvas,
      Rect.fromLTWH(0, top, l.size.width, 80 * l.unit),
      placeholder,
      () {
        for (final w in PpiTheme.placeholderWords) {
          _run(
            canvas,
            l,
            w.text,
            PpiTheme.placeholderSize,
            w.tracking,
            PpiTheme.placeholder,
            PpiTheme.placeholderBaseline,
            w.x,
          );
        }
      },
    );
  }

  // The note.
  final style = ppiText(PpiTheme.noteSize * l.pointScale, PpiTheme.noteInk);
  for (var i = 0; i < PpiTheme.noteLines.length; i++) {
    final amount = PpiMotion.noteLine(time, i);
    if (amount <= 0) continue;
    final line = PpiTheme.noteLines[i];
    final box = l.lineBox(
      PpiTheme.noteSize,
      PpiTheme.noteFirstBaseline + i * PpiTheme.notePitch,
    );
    final word = l.noteWords[i];
    final baseline = box.top + box.baselineInside;
    final mark = line.isCity
        ? PpiMotion.cityLine(time)
        : PpiMotion.highlight(time, PpiMotion.passes[i]);
    final wordOpacity = line.isCity
        ? 1.0
        : PpiMotion.word(time, PpiMotion.passes[i]);
    canvas.save();
    canvas.translate(0, (1 - amount) * PpiMotion.noteInRise);
    paintGroup(
      canvas,
      Rect.fromLTWH(0, box.top - 4, l.size.width, box.lineHeight + 8),
      amount,
      () {
        _text(canvas, line.prefix, style, l.px(PpiTheme.noteLeft), baseline);
        if (mark > 0) {
          if (line.isCity) {
            final h = l.px(PpiTheme.underlineStroke);
            final cy = baseline + l.px(PpiTheme.underlineGap) + h / 2;
            final w = word.width * math.max(mark, .001);
            _fill.color = PpiTheme.detect;
            canvas.drawRRect(
              RRect.fromRectXY(
                Rect.fromLTWH(word.left, cy - h / 2, w, h),
                h / 2 * math.max(mark, .001),
                h / 2,
              ),
              _fill,
            );
          } else {
            final over = l.px(PpiTheme.markerOver);
            final h =
                box.lineHeight * (PpiTheme.markerBottom - PpiTheme.markerTop);
            final cy =
                box.top +
                box.lineHeight *
                    (PpiTheme.markerTop + PpiTheme.markerBottom) /
                    2;
            final r = l.px(PpiTheme.markerRadius);
            final s = math.max(mark, .001);
            _fill.color = PpiTheme.marker;
            canvas.drawRRect(
              RRect.fromRectXY(
                Rect.fromLTWH(
                  word.left - over,
                  cy - h / 2,
                  (word.width + 2 * over) * s,
                  h,
                ),
                r * s,
                r,
              ),
              _fill,
            );
          }
        }
        paintGroup(canvas, word.inflate(4), wordOpacity, () {
          _text(canvas, line.place, style, word.left, baseline);
        });
        _text(canvas, line.suffix, style, word.right, baseline);
      },
    );
    canvas.restore();
  }

  // The paste control.
  paintAbout(canvas, Offset(l.px(603), l.y(2031)), () {
    final paste = PpiTheme.paste;
    _text(
      canvas,
      paste.text,
      typeStyle(
        paste.size * l.pointScale,
        PpiTheme.ink,
        weight: FontWeight.w800,
        kerning: paste.tracking * l.pointScale,
      ),
      l.px(paste.left),
      l.y(paste.baseline),
    );
    final clip = PpiTheme.clipboard;
    final s = l.unit;
    final o = Offset(l.px(clip.x), l.y(clip.y));
    final w = l.px(clip.width), h = l.px(clip.height);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.8 * s
      ..color = PpiTheme.glyph;
    canvas.drawRRect(
      RRect.fromRectXY(
        Rect.fromLTWH(o.dx + 1.9 * s, o.dy + 5.9 * s, w - 3.8 * s, h - 7.8 * s),
        5 * s,
        5 * s,
      ),
      line,
    );
    final tab = RRect.fromRectXY(
      Rect.fromLTWH(o.dx + 8.9 * s, o.dy + 1.9 * s, w - 17.8 * s, 8.7 * s),
      3 * s,
      3 * s,
    );
    _fill.color = PpiTheme.white;
    canvas.drawRRect(tab, _fill);
    canvas.drawRRect(tab, line);
  }, scale: PpiMotion.lerp(1, PpiMotion.pressScale, pastePress));
}

/// `PastePlacesImportMap.path`: absolute M, L, C and Z.
Path ppiSvg(String d) {
  final path = Path();
  final t = d.split(' ');
  var i = 0;
  double n() => double.parse(t[i++]);
  while (i < t.length) {
    switch (t[i++]) {
      case 'M':
        path.moveTo(n(), n());
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      case 'Z':
        path.close();
    }
  }
  return path;
}

/// The paper map of the invented city, card-local; [unit] is points per reference px.
void drawMap(Canvas canvas, double unit) {
  final w = PpiTheme.card.width, h = PpiTheme.card.height;
  final bounds = Rect.fromLTWH(0, 0, w, h);
  canvas.save();
  canvas.scale(unit);
  canvas.save();
  canvas.clipRRect(
    RRect.fromRectXY(bounds, PpiTheme.cardRadius, PpiTheme.cardRadius),
  );
  final fill = Paint()..color = PpiTheme.land;
  canvas.drawRect(bounds, fill);
  fill.color = PpiTheme.park;
  for (final (cx, cy, rx, ry) in PpiTheme.parks) {
    canvas.drawOval(Rect.fromLTRB(cx - rx, cy - ry, cx + rx, cy + ry), fill);
  }
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  // Minor streets: a slightly turned grid.
  canvas.save();
  canvas.translate(w / 2, h / 2);
  canvas.rotate(PpiTheme.minorAngle * math.pi / 180);
  canvas.translate(-w / 2, -h / 2);
  final lines = Path();
  for (var x = -w; x < 2 * w; x += PpiTheme.minorGap) {
    lines
      ..moveTo(x, -h)
      ..lineTo(x, 2 * h);
  }
  for (var y = -h; y < 2 * h; y += PpiTheme.minorGap * 1.3) {
    lines
      ..moveTo(-w, y)
      ..lineTo(2 * w, y);
  }
  canvas.drawPath(
    lines,
    stroke
      ..color = PpiTheme.minor
      ..strokeWidth = PpiTheme.minorW,
  );
  canvas.restore();

  final river = ppiSvg(PpiTheme.river);
  canvas.drawPath(
    river,
    stroke
      ..color = PpiTheme.shore
      ..strokeWidth = PpiTheme.shoreW,
  );
  canvas.drawPath(
    river,
    stroke
      ..color = PpiTheme.water
      ..strokeWidth = PpiTheme.riverW,
  );
  final majors = [for (final d in PpiTheme.major) ppiSvg(d)];
  stroke
    ..color = PpiTheme.casing
    ..strokeWidth = PpiTheme.casingW;
  for (final m in majors) {
    canvas.drawPath(m, stroke);
  }
  stroke
    ..color = PpiTheme.street
    ..strokeWidth = PpiTheme.majorW;
  for (final m in majors) {
    canvas.drawPath(m, stroke);
  }

  final sea = ppiSvg(PpiTheme.sea);
  fill.color = PpiTheme.water;
  canvas.drawPath(sea, fill);
  canvas.drawPath(
    sea,
    stroke
      ..color = PpiTheme.shore
      ..strokeWidth = PpiTheme.seaShoreW,
  );

  // Creases where the paper was folded.
  final crease = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = PpiTheme.creaseW;
  for (var i = 1; i < PpiMotion.foldPanels; i++) {
    final at = h * i / PpiMotion.foldPanels;
    crease.color = PpiTheme.creaseDark;
    canvas.drawLine(
      Offset(0, at - PpiTheme.creaseW / 2),
      Offset(w, at - PpiTheme.creaseW / 2),
      crease,
    );
    crease.color = PpiTheme.creaseLight;
    canvas.drawLine(
      Offset(0, at + PpiTheme.creaseW / 2),
      Offset(w, at + PpiTheme.creaseW / 2),
      crease,
    );
  }
  canvas.restore();

  // The text area's hairline.
  const hair = PpiTheme.hairline;
  canvas.drawRRect(
    RRect.fromRectXY(
      Rect.fromLTWH(hair / 2, hair / 2, w - hair, h - hair),
      PpiTheme.cardRadius - hair / 2,
      PpiTheme.cardRadius - hair / 2,
    ),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = hair
      ..color = PpiTheme.cardBorder,
  );
  canvas.restore();
}

/// The route through the places (Catmull-Rom through the dots), card-local points.
Path ppiRoute(double unit) {
  final p = [for (final (x, y) in PpiTheme.spots) Offset(x * unit, y * unit)];
  final path = Path()..moveTo(p[0].dx, p[0].dy);
  for (var i = 0; i < p.length - 1; i++) {
    final p0 = p[math.max(0, i - 1)], p1 = p[i], p2 = p[i + 1];
    final p3 = p[math.min(p.length - 1, i + 2)];
    path.cubicTo(
      p1.dx + (p2.dx - p0.dx) / 6,
      p1.dy + (p2.dy - p0.dy) / 6,
      p2.dx - (p3.dx - p1.dx) / 6,
      p2.dy - (p3.dy - p1.dy) / 6,
      p2.dx,
      p2.dy,
    );
  }
  return path;
}

/// Everything but the live text field and the buttons' hit areas (`PastePlacesImportScene.swift`).
class PpiPainter extends CustomPainter {
  PpiPainter({required this.frame, required this.layout, required this.faces})
    : super(repaint: frame.revision);

  final PpiFrame frame;
  final PpiLayout layout;
  final PpiFaces? Function() faces;

  static final _digits = [
    for (final c in PpiTheme.noteText.runes.length.toString().split(''))
      int.parse(c),
  ];

  late final ui.PathMetric _route = ppiRoute(
    layout.unit,
  ).computeMetrics().first;
  late final Paint _page = _pagePaint();

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final t = frame.time;
    canvas.drawRect(
      Rect.fromLTWH(0, l.deltaY, l.size.width, l.size.height - l.deltaY),
      _page,
    );
    _glow(canvas, PpiTheme.glowBand);
    _glow(canvas, PpiTheme.glowCorner);
    if (!PpiMotion.panels(t)) {
      drawCardFace(canvas, l, t, frame.pastePress, frame.draftCount > 0);
    }
    _paper(canvas, t);
    _icons(canvas, t);
    _heading(canvas);
    _hint(canvas);
    _tip(canvas, t);
    _counter(canvas, t);
    _startButton(canvas, t);
    _close(canvas);
    _chips(canvas, t);
  }

  Paint _pagePaint() {
    final l = layout;
    final heightInReference = (l.size.height - l.deltaY) / l.unit;
    return Paint()
      ..shader = ui.Gradient.linear(
        Offset(0, l.deltaY),
        Offset(0, l.size.height),
        [for (final s in PpiTheme.pageStops) rgb(s.$2)],
        [
          for (final s in PpiTheme.pageStops)
            math.min(1, s.$1 / heightInReference),
        ],
      );
  }

  void _glow(
    Canvas canvas,
    ({
      double centerX,
      double centerY,
      double radiusX,
      double radiusY,
      int color,
      double opacity,
    })
    g,
  ) {
    final l = layout;
    final c = Offset(l.px(g.centerX), l.y(g.centerY));
    final r = l.px(g.radiusX);
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(1, g.radiusY / g.radiusX);
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, r, [
          rgb(g.color, g.opacity),
          rgb(g.color, 0),
        ]),
    );
    canvas.restore();
  }

  // MARK: the paper

  void _paper(Canvas canvas, double t) {
    if (!PpiMotion.panels(t)) return;
    final l = layout;
    final card = l.cardRect;
    final deg = PpiMotion.fold(t);
    final f = faces();
    final onMap = PpiMotion.mapFace(t);
    final image = f == null
        ? null
        : (onMap ? f.map : (t < 6 ? f.note : f.rest));
    final k = l.pointScale;
    if (deg == 0) {
      _face(canvas, image, card, f?.dpr ?? 1, 0, 1);
    } else {
      // The paper's shadow on the page.
      final th = deg.abs() * math.pi / 180;
      final stack = card.height * math.cos(th);
      final rect = Rect.fromLTWH(
        card.left + 6 * k,
        card.top + PpiMotion.foldShadowY * k,
        card.width - 12 * k,
        math.max(stack, 4 * k),
      );
      canvas.drawRRect(
        RRect.fromRectXY(rect, 12 * k, 12 * k),
        Paint()
          ..color = PpiTheme.ink.withValues(
            alpha: PpiMotion.foldShadowOpacity * math.sin(th),
          )
          ..maskFilter = MaskFilter.blur(
            BlurStyle.normal,
            PpiMotion.foldShadowBlur * k / 2,
          ),
      );
      const count = PpiMotion.foldPanels;
      final ph = card.height / count;
      final perspective = PpiMotion.foldPerspective * k;
      final radius = l.px(PpiTheme.cardRadius);
      for (var i = 0; i < count; i++) {
        final (ty, _, shade) = PpiMotion.panel(i, deg, ph, perspective);
        final (cosine, kk) = PpiMotion.panelProjection(i, deg, perspective);
        canvas.save();
        canvas.translate(card.center.dx, card.top + ty + (i + .5) * ph);
        final m = Float64List(16)
          ..[0] = 1
          ..[5] = cosine
          ..[7] = -kk
          ..[10] = 1
          ..[15] = 1;
        canvas.transform(m);
        final dst = Rect.fromLTWH(-card.width / 2, -ph / 2, card.width, ph);
        _face(canvas, image, dst, f?.dpr ?? 1, i, count);
        if (shade > .002) {
          canvas.clipRect(dst);
          _fill.color = PpiTheme.ink.withValues(alpha: shade);
          canvas.drawRRect(
            RRect.fromRectXY(
              Rect.fromLTWH(
                dst.left,
                dst.top - i * ph,
                card.width,
                card.height,
              ),
              radius,
              radius,
            ),
            _fill,
          );
        }
        canvas.restore();
      }
    }
    if (onMap && deg.abs() < 3) _pins(canvas, t);
  }

  /// Strip [i] of [n] of a face image into [dst]; blank paper while the image is missing.
  void _face(
    Canvas canvas,
    ui.Image? image,
    Rect dst,
    double dpr,
    int i,
    int n,
  ) {
    if (image == null) {
      final r = layout.px(PpiTheme.cardRadius);
      _fill.color = PpiTheme.white;
      canvas.save();
      canvas.clipRect(dst);
      canvas.drawRRect(
        RRect.fromRectXY(
          Rect.fromLTWH(
            dst.left,
            dst.top - i * dst.height,
            dst.width,
            dst.height * n,
          ),
          r,
          r,
        ),
        _fill,
      );
      canvas.restore();
      return;
    }
    final h = image.height.toDouble();
    final src = Rect.fromLTRB(
      0,
      h * i / n,
      image.width.toDouble(),
      h * (i + 1) / n,
    );
    canvas.drawImageRect(image, src, dst, _image);
  }

  void _pins(Canvas canvas, double t) {
    final l = layout;
    final k = l.pointScale, u = l.unit;
    final card = l.cardRect;
    canvas.save();
    canvas.translate(card.left, card.top);
    final shadow = Paint()
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        PpiTheme.pinShadowBlur * k / 2,
      );
    for (var i = 0; i < PpiTheme.spots.length; i++) {
      final alpha = PpiMotion.contact(t, i);
      if (alpha <= 0) continue;
      final h = PpiMotion.dropAt(t, i).$1;
      final (sx, sy) = PpiTheme.spots[i];
      final rx = PpiTheme.pinShadowRx * k * (1 + .5 * h);
      final ry = PpiTheme.pinShadowRy * k * (1 + .5 * h);
      final cy = sy * u + PpiTheme.pinDotR * .4 * k;
      shadow.color = PpiTheme.ink.withValues(alpha: alpha.clamp(0, 1));
      canvas.drawOval(
        Rect.fromLTRB(sx * u - rx, cy - ry, sx * u + rx, cy + ry),
        shadow,
      );
    }
    final end = PpiMotion.route(t);
    if (end > .001) {
      final part = _route.extractPath(0, _route.length * end);
      canvas.drawPath(
        part,
        _stroke
          ..color = PpiTheme.routeCasing
          ..strokeWidth = PpiTheme.pinRouteCasing * k,
      );
      canvas.drawPath(
        part,
        _stroke
          ..color = PpiTheme.route
          ..strokeWidth = PpiTheme.pinRoute * k,
      );
    }
    for (var i = 0; i < PpiTheme.spots.length; i++) {
      final d = PpiMotion.dot(t, i);
      if (d <= 0) continue;
      final g = .6 + .4 * d;
      final (sx, sy) = PpiTheme.spots[i];
      final c = Offset(sx * u, sy * u);
      _fill.color = PpiTheme.dotRing.withValues(alpha: d);
      canvas.drawCircle(c, PpiTheme.pinDotR * k * g, _fill);
      _fill.color = PpiTheme.dot.withValues(alpha: d);
      canvas.drawCircle(c, PpiTheme.pinCoreR * k * g, _fill);
    }
    canvas.restore();
  }

  // MARK: the page's type

  void _icons(Canvas canvas, double t) {
    final l = layout;
    final fan = PpiMotion.fan(t);
    for (final (name, spec) in PpiTheme.icons) {
      final image = PpiResources.images[name];
      if (image == null) continue;
      final (rotation, dx, dy, scale) = PpiMotion.fans[name]!;
      final c = Offset(
        l.px(spec.x + spec.width / 2) + dx * l.pointScale * fan,
        l.y(spec.y + spec.height / 2) + dy * l.pointScale * fan,
      );
      final w = l.px(spec.width), h = l.px(spec.height);
      paintAbout(
        canvas,
        c,
        () {
          canvas.drawImageRect(
            image,
            Rect.fromLTWH(
              0,
              0,
              image.width.toDouble(),
              image.height.toDouble(),
            ),
            Rect.fromCenter(center: c, width: w, height: h),
            Paint()..filterQuality = FilterQuality.high,
          );
        },
        scale: PpiMotion.lerp(1, scale, fan),
        rotation: rotation * fan * math.pi / 180,
      );
    }
  }

  void _heading(Canvas canvas) {
    for (final line in PpiTheme.headingLines) {
      for (final w in line.words) {
        _run(
          canvas,
          layout,
          w.text,
          PpiTheme.headingSize,
          w.tracking,
          PpiTheme.ink,
          line.baseline,
          w.x,
          extra: true,
        );
      }
    }
  }

  void _hint(Canvas canvas) {
    final l = layout;
    textPainter(
      PpiTheme.pin.text,
      PpiLayout.pinStyle(PpiTheme.pin.size * l.pointScale),
    ).paint(canvas, Offset(l.px(PpiTheme.pin.left), l.y(PpiTheme.pin.top)));
    for (final line in PpiTheme.hintLines) {
      for (final w in line.words) {
        _run(
          canvas,
          l,
          w.text,
          PpiTheme.hintSize,
          w.tracking,
          PpiTheme.hint,
          line.baseline,
          w.x,
        );
      }
    }
  }

  void _tip(Canvas canvas, double t) {
    final l = layout;
    for (final w in PpiTheme.tipWords) {
      _run(
        canvas,
        l,
        w.text,
        PpiTheme.hintSize,
        w.tracking,
        PpiTheme.hint,
        PpiTheme.tipBaseline,
        w.x,
      );
    }
    final dash = PpiTheme.tipDash;
    _fill.color = PpiTheme.hint;
    canvas.drawRect(
      Rect.fromLTWH(
        l.px(dash.x),
        l.y(dash.y),
        l.px(dash.width),
        l.px(dash.height),
      ),
      _fill,
    );
    final underline = PpiMotion.tipLine(t);
    if (underline > 0) {
      final line = PpiTheme.tipUnderline;
      final s = math.max(underline, .001);
      final h = l.px(line.height);
      _fill.color = PpiTheme.detect;
      canvas.drawRRect(
        RRect.fromRectXY(
          Rect.fromLTWH(l.px(line.x), l.y(line.y), l.px(line.width) * s, h),
          h / 2 * s,
          h / 2,
        ),
        _fill,
      );
    }
  }

  static String _grouped(int value) {
    final digits = value.toString();
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
      out.write(digits[i]);
    }
    return out.toString();
  }

  void _counter(Canvas canvas, double t) {
    final l = layout;
    final word = PpiTheme.counterWords[0];
    final second = PpiTheme.counterWords[1];
    if (frame.draftCount > 0) {
      _run(
        canvas,
        l,
        '${_grouped(frame.draftCount)}/${_grouped(PpiTheme.inputMax)} characters',
        PpiTheme.counterSize,
        word.tracking,
        PpiTheme.counter,
        PpiTheme.counterBaseline,
        word.x,
      );
      return;
    }
    final master = PpiMotion.count(t);
    final rolling = master > 0;
    final box = l.lineBox(PpiTheme.counterSize, PpiTheme.counterBaseline);
    final tracking = word.tracking * l.pointScale;
    final columnWidth = PpiTheme.textDigitAdvance * box.fontSize + tracking;
    final zeroWidth = PpiTheme.zeroAdvance * box.fontSize + tracking;
    final out = t >= PpiMotion.countOutStart;
    final span = out ? PpiMotion.countOutDuration : PpiMotion.countInDuration;
    final stagger = out ? PpiMotion.countOutStagger : PpiMotion.countInStagger;
    final n = _digits.length;
    var totalShift = 0.0;
    final x0 = l.px(word.x);
    final baseline = l.y(PpiTheme.counterBaseline);
    final plain = ppiText(box.fontSize, PpiTheme.counter);
    if (!rolling) {
      _run(
        canvas,
        l,
        word.text,
        PpiTheme.counterSize,
        word.tracking,
        PpiTheme.counter,
        PpiTheme.counterBaseline,
        word.x,
      );
    } else {
      var preceding = 0.0;
      for (var i = 0; i < n; i++) {
        final shift = PpiMotion.slot(master, i, n, span, stagger);
        final steps = _digits[i] + 10 * i;
        final grow = i == n - 1 ? 1.0 : PpiMotion.clamp(shift * 3);
        final left = x0 - (columnWidth - zeroWidth) / 2 + preceding;
        if (grow > 0) {
          final column = Rect.fromLTWH(
            left,
            box.top,
            columnWidth,
            box.lineHeight,
          );
          paintGroup(canvas, column, grow, () {
            canvas.save();
            canvas.clipRect(column);
            final offset = shift * steps;
            final first = offset.floor();
            for (var v = first; v <= math.min(steps, first + 1); v++) {
              final rowBaseline = baseline + (v - offset) * box.lineHeight;
              _text(
                canvas,
                '${v % 10}',
                plain,
                column.center.dx,
                rowBaseline,
                anchor: .5,
              );
            }
            canvas.restore();
          });
        }
        if (i < n - 1) preceding += PpiMotion.clamp(shift * 3) * columnWidth;
      }
      totalShift = preceding;
      _text(
        canvas,
        word.text.substring(1),
        plain,
        x0 + zeroWidth + totalShift,
        baseline,
      );
    }
    _run(
      canvas,
      l,
      second.text,
      PpiTheme.counterSize,
      second.tracking,
      PpiTheme.counter,
      PpiTheme.counterBaseline,
      second.x + totalShift / l.unit,
    );
  }

  void _startButton(Canvas canvas, double t) {
    final l = layout;
    final b = PpiTheme.button;
    final rect = Rect.fromLTWH(
      l.px(b.x),
      l.y(b.y),
      l.px(b.width),
      l.px(b.height),
    );
    final fill = math.max(PpiMotion.fill(t), frame.draftFill);
    final (oldGone, newIn) = PpiMotion.labels(t);
    final k = l.pointScale;
    paintAbout(canvas, rect.center, () {
      canvas.save();
      canvas.clipRRect(
        RRect.fromRectXY(rect, rect.height / 2, rect.height / 2),
      );
      _fill.color = PpiTheme.buttonFill;
      canvas.drawRect(rect, _fill);
      if (fill > 0) {
        _fill.color = PpiTheme.buttonSolid;
        canvas.drawRect(rect.shift(Offset((fill - 1) * rect.width, 0)), _fill);
      }
      canvas.restore();

      final size = PpiTheme.start.size * k;
      final tracking = PpiTheme.start.tracking * k;
      final style = ppiText(
        size,
        PpiTheme.white,
        tracking: tracking,
        extra: true,
      );
      final baseline = l.y(PpiTheme.start.baseline);
      final band = Rect.fromLTWH(0, rect.top, l.size.width, rect.height);
      if (oldGone < 1) {
        paintGroup(canvas, band, 1 - oldGone, () {
          _text(
            canvas,
            PpiTheme.start.text,
            style,
            l.size.width / 2,
            baseline - PpiMotion.labelShift * k * oldGone,
            anchor: .5,
          );
        });
      }
      if (newIn > 0) {
        paintGroup(canvas, band, newIn, () {
          _found(
            canvas,
            style,
            baseline + PpiMotion.labelShift * k * (1 - newIn),
            t,
          );
        });
      }
    }, scale: PpiMotion.lerp(1, PpiMotion.pressScale, frame.startPress));
  }

  void _found(Canvas canvas, TextStyle style, double baseline, double t) {
    final l = layout;
    final box = l.lineBox(PpiTheme.start.size, PpiTheme.start.baseline);
    final columnWidth =
        PpiTheme.extraDigitAdvance * box.fontSize +
        PpiTheme.start.tracking * l.pointScale;
    final found = PpiMotion.foundCount(t);
    final count = math.max(1.0, found);
    final plural = PpiMotion.clamp(found - 1);
    final prefix = textPainter(PpiTheme.foundPrefix, style);
    final suffix = textPainter(PpiTheme.foundSuffix, style);
    final s = textPainter(PpiTheme.foundPlural, style);
    final total = prefix.width + columnWidth + suffix.width + s.width;
    var x = (l.size.width - total) / 2;
    paintBaseline(canvas, prefix, x, baseline);
    x += prefix.width;
    final top = baseline - box.baselineInside;
    final column = Rect.fromLTWH(x, top, columnWidth, box.lineHeight);
    canvas.save();
    canvas.clipRect(column);
    final offset = count - 1;
    final first = offset.floor();
    for (var v = first; v <= math.min(PpiMotion.places - 1, first + 1); v++) {
      _text(
        canvas,
        '${v + 1}',
        style,
        column.center.dx,
        baseline + (v - offset) * box.lineHeight,
        anchor: .5,
      );
    }
    canvas.restore();
    x += columnWidth;
    paintBaseline(canvas, suffix, x, baseline);
    x += suffix.width;
    if (plural > 0) {
      paintGroup(
        canvas,
        Rect.fromLTWH(x - 2, top, s.width + 4, box.lineHeight),
        plural,
        () {
          paintBaseline(canvas, s, x, baseline);
        },
      );
    }
  }

  void _close(Canvas canvas) {
    final l = layout;
    final c = PpiTheme.close;
    final p = frame.closePress;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = l.px(c.stroke)
      ..color = PpiTheme.ink.withValues(
        alpha: PpiMotion.lerp(1, PpiMotion.closeDim, p),
      );
    paintAbout(canvas, Offset(l.px(1098), l.y(224.5)), () {
      canvas.drawLine(
        Offset(l.px(c.x1), l.y(c.y1)),
        Offset(l.px(c.x2), l.y(c.y2)),
        paint,
      );
      canvas.drawLine(
        Offset(l.px(c.x2), l.y(c.y1)),
        Offset(l.px(c.x1), l.y(c.y2)),
        paint,
      );
    }, scale: PpiMotion.lerp(1, PpiMotion.closeScale, p));
  }

  // MARK: chips

  void _chips(Canvas canvas, double t) {
    final l = layout;
    final card = l.cardRect;
    for (var i = 0; i < PpiMotion.places; i++) {
      final (sx, sy) = PpiTheme.spots[i];
      _chip(
        canvas,
        i,
        PpiTheme.noteLines[i + 1].place,
        t,
        l.noteWords[i + 1],
        l.chips[i],
        Offset(card.left + l.px(sx), card.top + l.px(sy)),
      );
    }
  }

  /// A place chip: starts as its word, hovers off the paper while it folds, flies on an arc to its
  /// place on the map and drops onto it as a pin (gravity, bounces, squash).
  void _chip(
    Canvas canvas,
    int index,
    String text,
    double time,
    Rect word,
    PpiChipSize size,
    Offset spot,
  ) {
    final l = layout;
    final k = l.pointScale;
    final pass = PpiMotion.placePasses[index];
    final lift = pass + PpiMotion.liftDelay;
    final pop = PpiMotion.pop(time, index);
    if (time < lift || pop >= 1) return;

    const s0 = PpiTheme.noteSize / PpiTheme.chipSize;
    const mapScale = PpiTheme.chipMapScale;
    final cx = size.width / 2, cy = size.height / 2;
    final hover = PpiMotion.hover(time, pass);
    final sA = s0 * (1 + PpiMotion.hoverGrow * hover);
    final ax = word.left - sA * (size.labelX - cx);
    final ay = word.top + word.height / 2 - PpiMotion.hoverRise * k * hover;
    final qy = spot.dy - (PpiTheme.pinDotR + PpiTheme.pinGap) * k;
    final bx = spot.dx - mapScale * (size.pinCenterX - cx);
    final by = qy - mapScale * (size.height - cy);
    final f = PpiMotion.flight(time, index);
    final fc = PpiMotion.clamp(f);
    final arc = math.sin(math.pi * fc);
    final (dh, imp) = PpiMotion.dropAt(time, index);
    final s =
        PpiMotion.lerp(sA, mapScale, fc) *
        (1 + PpiMotion.flyGrow * arc) *
        (1 - PpiMotion.popShrink * pop);
    final sxScale = s * (1 + PpiMotion.dropSquashX * imp);
    final syScale = s * (1 - PpiMotion.dropSquashY * imp);
    final x = PpiMotion.lerp(ax, bx, f);
    final y =
        PpiMotion.lerp(ay, by - PpiMotion.dropHeight * k * dh, f) -
        PpiMotion.flyArc * k * arc +
        (s - syScale) * cy -
        PpiMotion.popRise * k * pop;
    final tilt = (index.isEven ? -1.0 : 1.0) * PpiMotion.flyTilt * arc;
    final pill = PpiMotion.chipPill(time, pass);
    final air = math.max(
      .45 * hover * (1 - fc),
      math.max(math.sin(math.pi * fc), .6 * dh * fc),
    );

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(tilt * math.pi / 180);
    canvas.scale(sxScale, syScale);
    canvas.translate(-cx, -cy);
    final bounds = Rect.fromLTWH(
      -40 * k,
      -40 * k,
      size.width + 80 * k,
      size.height + 80 * k,
    );
    paintGroup(canvas, bounds, 1 - pop, () {
      final shape = RRect.fromRectXY(
        Rect.fromLTWH(0, 0, size.width, size.height),
        l.px(PpiTheme.chipRadius),
        l.px(PpiTheme.chipRadius),
      );
      if (pill > 0) {
        final radius = (2 + 9 * air) * k;
        canvas.drawRRect(
          shape.shift(Offset(0, (1 + 9 * air) * k)),
          Paint()
            ..color = PpiTheme.ink.withValues(
              alpha: (.05 + .15 * air) * pill * pill,
            )
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, radius / 2),
        );
        paintGroup(canvas, shape.outerRect.inflate(2), pill, () {
          _fill.color = PpiTheme.white;
          canvas.drawRRect(shape, _fill);
          final hair = l.px(PpiTheme.hairline);
          canvas.drawRRect(
            shape.deflate(hair / 2),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = hair
              ..color = PpiTheme.cardBorder,
          );
          final pin = textPainter(
            PpiTheme.pin.text,
            PpiLayout.pinStyle(PpiTheme.chipPinSize * k),
          );
          pin.paint(
            canvas,
            Offset(size.pinCenterX - pin.width / 2, cy - pin.height / 2),
          );
        });
      }
      final fs = PpiTheme.chipSize * k;
      _text(
        canvas,
        text,
        ppiText(fs, PpiTheme.ink),
        size.labelX,
        cy + (PpiTheme.anybodyAscent - PpiTheme.anybodyDescent) / 2 * fs,
      );
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(PpiPainter old) =>
      old.layout != layout || old.frame != frame;
}
