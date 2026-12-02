import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'morph_bubble_column.dart';
import 'motion.dart';

typedef _M = MorphBubbleColumnMetrics;

/// Draws one frame (Swift's `MorphBubbleColumnPainter`): the page, the card and its grid, the header and
/// the site labels, the column, the open photo and its details, then the rail, the pill and the bar.
class MorphBubbleColumnPainter extends CustomPainter {
  MorphBubbleColumnPainter(this.state, Listenable repaint)
    : super(repaint: repaint);

  final MorphBubbleColumnState state;

  /// The engine time the photos arrived at (they fade in over `imageFade`); far past when preloaded.
  double photosAt = double.infinity;

  // Static layers, recorded once per size (and when the avatar arrives).
  ui.Picture? _back, _front;
  Object? _key;

  // Reused paths and paints: nothing per bubble or pixel is allocated in the frame.
  final _shape = Path();
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _image = Paint()..filterQuality = FilterQuality.medium;
  static final Map<String, (Path, int)> _figureTable = _buildFigures();
  ui.Gradient? _shadeTop, _shadeLow;
  Path? _clockPath;

  static TextStyle _menlo(double size) => TextStyle(
    fontFamily: 'Menlo',
    fontFamilyFallback: const ['Menlo-Bold', 'Courier New', 'monospace'],
    fontWeight: FontWeight.bold,
    fontSize: size,
    color: const Color(0xFFFFFFFF),
  );

  static final _tiny = _menlo(8),
      _label = _menlo(9),
      _caption = _menlo(10),
      _heading = _menlo(25);
  final _styles = <(double, int), TextStyle>{};

  /// A Menlo Bold style of [base]'s size in [hex] at [alpha], quantised so the text cache stays bounded.
  TextStyle _style(TextStyle base, int hex, double alpha) {
    final a = (clamp01(alpha) * 50).round();
    return _styles[(base.fontSize!, hex << 8 | a)] ??= base.copyWith(
      color: rgb(hex, a / 50),
    );
  }

  static Map<String, (Path, int)> _buildFigures() {
    final out = <String, (Path, int)>{};
    for (final ch in '0123456789+'.split('')) {
      final rows = mbcGlyphs[ch]!;
      out[ch] = (_glyphPath([rows], 0, 0, 1, _M.pixelGap), rows.first.length);
    }
    return out;
  }

  /// The lit pixels of [rows] as squares [px] wide with [gap] between them, top left at ([x], [y]).
  static Path _glyphPath(
    List<List<String>> rows,
    double x,
    double y,
    double px,
    double gap,
  ) {
    final path = Path();
    var left = x;
    for (final glyph in rows) {
      for (var r = 0; r < glyph.length; r++) {
        for (var c = 0; c < glyph[r].length; c++) {
          if (glyph[r][c] != '1') continue;
          path.addRect(
            Rect.fromLTWH(
              left + c * px + gap / 2,
              y + r * px + gap / 2,
              px - gap,
              px - gap,
            ),
          );
        }
      }
      left += (glyph.first.length + 1) * px;
    }
    return path;
  }

  /// The card's outline: a rectangle with a soft-cornered notch in its right edge.
  static Path cardPath(Rect card) {
    final l = card.left, t = card.top, r = card.right, b = card.bottom;
    final n0 = t + card.height * _M.notchAt - _M.notchHeight / 2;
    final n1 = n0 + _M.notchHeight;
    final inner = r - _M.notchDepth;
    const rad = _M.notchRadius;
    return Path()
      ..moveTo(l, t)
      ..lineTo(r, t)
      ..lineTo(r, n0 - rad)
      ..arcToPoint(Offset(r - rad, n0), radius: const Radius.circular(rad))
      ..lineTo(inner + rad, n0)
      ..arcToPoint(
        Offset(inner, n0 + rad),
        radius: const Radius.circular(rad),
        clockwise: false,
      )
      ..lineTo(inner, n1 - rad)
      ..arcToPoint(
        Offset(inner + rad, n1),
        radius: const Radius.circular(rad),
        clockwise: false,
      )
      ..lineTo(r - rad, n1)
      ..arcToPoint(Offset(r, n1 + rad), radius: const Radius.circular(rad))
      ..lineTo(r, b)
      ..lineTo(l, b)
      ..close();
  }

  /// A rounded rectangle whose corners are quarter superellipses (Swift's `shapePath`), into [_shape].
  Path _shapePath(double x, double y, double w, double h, double rf, double n) {
    final rc = math.max(0.0, math.min(rf, 1.0)) * math.min(w, h) * .5;
    final e = 2 / math.max(2.0, n);
    _shape.reset();
    for (var k = 0; k < 4; k++) {
      final cx = k < 2 ? x + w - rc : x + rc;
      final cy = (k == 0 || k == 3) ? y + rc : y + h - rc;
      final a0 = -math.pi / 2 + k * math.pi / 2;
      for (var i = 0; i <= 14; i++) {
        final a = a0 + i / 14 * (math.pi / 2);
        final c = math.cos(a), s = math.sin(a);
        final px = cx + rc * c.sign * math.pow(c.abs(), e);
        final py = cy + rc * s.sign * math.pow(s.abs(), e);
        if (k == 0 && i == 0) {
          _shape.moveTo(px, py);
        } else {
          _shape.lineTo(px, py);
        }
      }
    }
    _shape.close();
    return _shape;
  }

  void _text(
    Canvas canvas,
    String s,
    TextStyle base,
    double x,
    double baseline,
    int hex,
    double alpha,
  ) {
    if (alpha <= .01) return;
    paintBaseline(
      canvas,
      textPainter(s, _style(base, hex, alpha)),
      x,
      baseline,
    );
  }

  double _advance(String s, TextStyle base) => textPainter(s, base).width;

  void _line(
    Canvas canvas,
    double x0,
    double y0,
    double x1,
    double y1,
    Color color,
    double width,
  ) {
    _stroke
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawLine(Offset(x0, y0), Offset(x1, y1), _stroke);
  }

  void _record(MorphBubbleColumnStage room) {
    final avatar = MorphBubbleColumnResources.avatar;
    final key = (
      room.width,
      room.height,
      room.top,
      room.bottom,
      avatar,
      state.widget.clock,
      state.widget.greeting,
    );
    if (key == _key) return;
    _key = key;
    _back?.dispose();
    _front?.dispose();
    final card = Rect.fromLTWH(
      _M.cardInset,
      _M.cardInset,
      room.width - 2 * _M.cardInset,
      room.height - 2 * _M.cardInset,
    );

    // Back: page, card, dot grid, the rail in the notch.
    var rec = ui.PictureRecorder();
    var c = Canvas(rec);
    c.drawRect(
      Offset.zero & Size(room.width, room.height),
      Paint()..color = rgb(_M.page),
    );
    final cardP = cardPath(card);
    c.drawPath(cardP, Paint()..color = rgb(_M.card));
    c.save();
    c.clipPath(cardP);
    final grid = Path();
    for (var gy = _M.gridStep / 2; gy < room.height; gy += _M.gridStep) {
      for (var gx = _M.gridStep / 2; gx < room.width; gx += _M.gridStep) {
        grid.addRect(Rect.fromLTWH(gx - .6, gy - .6, 1.2, 1.2));
      }
    }
    c.drawPath(grid, Paint()..color = rgb(_M.gridDot));
    c.restore();
    _rail(c, card);
    _back = rec.endRecording();
    _clockPath = _glyphPath(
      [
        for (final ch in state.widget.clock.split(''))
          mbcGlyphs[ch] ?? mbcGlyphs[' ']!,
      ],
      _M.cardInset + 22,
      math.max(room.top, 50) + 50,
      3.2,
      .7,
    );

    // Front: the pill and the bar's still parts.
    rec = ui.PictureRecorder();
    c = Canvas(rec);
    _pill(c, room, avatar);
    _barStatic(c, room);
    _front = rec.endRecording();

    _shadeTop = ui.Gradient.linear(
      Offset(0, card.top),
      Offset(0, card.top + 240),
      [const Color(0x4D000000), const Color(0x00000000)],
    );
    final low = _M.barTop(room) - 230;
    _shadeLow = ui.Gradient.linear(Offset(0, low), Offset(0, card.bottom), [
      const Color(0x00000000),
      const Color(0x57000000),
    ]);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final e = state.shown;
    final room = e.stage;
    if (room.width <= 0 || room.height <= 0) return;
    _record(room);
    final sites = state.widget.sites;
    final card = Rect.fromLTWH(
      _M.cardInset,
      _M.cardInset,
      room.width - 2 * _M.cardInset,
      room.height - 2 * _M.cardInset,
    );
    final now = e.elapsed;
    final o = e.open;
    final which = e.openSite;
    final column = e.boxes;
    final still = e.reducedMotion;
    final photos = MorphBubbleColumnResources.photos;
    final photoAlpha = clamp01((now - photosAt) / _M.imageFade);

    canvas.drawPicture(_back!);
    canvas.save();
    canvas.clipRect(card);

    // The header and the site labels fade as a photo opens over them.
    final chrome = clamp01(1 - o * 1.6);
    if (chrome > 0) {
      final date = state.widget.date;
      for (var i = 0; i < date.length; i++) {
        _text(
          canvas,
          date[i],
          _tiny,
          card.left + 30,
          math.max(22, room.top - 30) + i * 11,
          _M.ink,
          chrome,
        );
      }
      _clock(canvas, chrome);
      for (var s = 0; s < column.length && s < sites.length; s++) {
        final enter = still
            ? 1.0
            : clamp01((now - _M.enterDelay - s * _M.enterStagger - .15) / .35);
        _siteLabel(
          canvas,
          sites[s],
          s,
          sites.length,
          column[s],
          card,
          chrome * enter,
        );
      }
    }

    for (var s = 0; s < column.length && s < sites.length; s++) {
      if (s == which) continue;
      final box = column[s];
      // The rest sink back a little and fade while one opens.
      final sink = still ? 1.0 : 1 - _M.sink * clamp01(o);
      final appear = still
          ? clamp01(now / .3)
          : clamp01((box.scale - _M.dot) / .3);
      _bubble(
        canvas,
        box.x + box.w * (1 - sink) / 2,
        box.y + box.h * (1 - sink) / 2,
        box.w * sink,
        box.h * sink,
        box,
        sites[s],
        photos[s],
        photoAlpha,
        appear * clamp01(1 - o),
      );
    }

    if (which >= 0 && which < column.length && which < sites.length) {
      final from = column[which];
      final site = sites[which];
      final full = still ? 1.0 : clamp01(o);
      // The bubble grows into the card: box, corners and squircle shoulder all morph to the card's rect.
      final w = mbcMix(from.w, card.width, full);
      final h = mbcMix(from.h, card.height, full);
      final half = math.max(1.0, math.min(w, h) / 2);
      final radius = mbcMix(
        from.r * math.min(from.w, from.h) / 2,
        _M.cardRadius,
        full,
      );
      final bx = mbcMix(from.x, card.left, full),
          by = mbcMix(from.y, card.top, full);
      final zoomed = 1 + _M.zoomPhoto * e.slider * full;
      void body() {
        canvas.save();
        canvas.clipPath(
          _shapePath(
            bx,
            by,
            w,
            h,
            math.min(1.0, radius / half),
            mbcMix(from.n, 2, full),
          ),
        );
        final rect = Rect.fromLTWH(bx, by, w, h);
        final photo = photos[which];
        if (photo == null || photoAlpha < 1)
          canvas.drawRect(rect, _fill..color = rgb(site.tint));
        if (photo != null) _cover(canvas, photo, rect, zoomed, photoAlpha);
        _details(
          canvas,
          room,
          card,
          site,
          clamp01((o - .72) / .28),
          e.shownFor,
          e.slider,
          now,
          still,
        );
        canvas.restore();
      }

      if (still) {
        // Without spatial motion the photo only fades in and out.
        paintGroup(canvas, card, clamp01(o), body);
      } else {
        body();
      }
    }
    canvas.restore();

    canvas.drawPicture(_front!);
    _barSlider(canvas, room, e.slider);
  }

  void _cover(
    Canvas canvas,
    ui.Image image,
    Rect rect,
    double zoom,
    double alpha,
  ) {
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    if (alpha <= 0 || rect.width <= 0 || rect.height <= 0) return;
    final fit = math.max(rect.width / iw, rect.height / ih) * zoom;
    final dw = iw * fit, dh = ih * fit;
    _image.color = Color.fromRGBO(255, 255, 255, alpha);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      Rect.fromLTWH(rect.center.dx - dw / 2, rect.center.dy - dh / 2, dw, dh),
      _image,
    );
  }

  void _bubble(
    Canvas canvas,
    double x,
    double y,
    double w,
    double h,
    MorphBubbleColumnBox box,
    MorphBubbleColumnSite site,
    ui.Image? photo,
    double photoAlpha,
    double alpha,
  ) {
    if (alpha <= .002 || w < .5) return;
    canvas.save();
    canvas.clipPath(_shapePath(x, y, w, h, box.r, box.n));
    final rect = Rect.fromLTWH(x, y, w, h);
    if (photo != null && photoAlpha >= 1) {
      // The photo covers the whole bubble: its alpha alone is the group's opacity.
      _cover(canvas, photo, rect, 1, alpha);
    } else {
      paintGroup(canvas, rect, alpha, () {
        canvas.drawRect(rect, _fill..color = rgb(site.tint));
        if (photo != null) _cover(canvas, photo, rect, 1, photoAlpha);
      });
    }
    canvas.restore();
  }

  void _siteLabel(
    Canvas canvas,
    MorphBubbleColumnSite site,
    int index,
    int count,
    MorphBubbleColumnBox box,
    Rect card,
    double alpha,
  ) {
    if (alpha <= .002) return;
    final x = card.left + 22;
    final cy = box.y + box.h / 2;
    final on = box.big;
    final number =
        '${(index + 1).toString().padLeft(2, '0')}/${count.toString().padLeft(2, '0')}';
    _text(
      canvas,
      number,
      _tiny,
      x,
      cy - 9,
      _M.muted,
      alpha * mbcMix(.7, 1, on),
    );
    _text(
      canvas,
      site.name,
      _label,
      x,
      cy + 3,
      _M.ink,
      alpha * mbcMix(.42, 1, on),
    );
    if (on <= .01) return;
    _text(canvas, site.coords, _tiny, x, cy + 15, _M.muted, alpha * on);
    // The leader: from just past the name to just short of the bubble, drawn out as it is selected.
    final from = x + _advance(site.name, _label) + 8;
    final to = box.x - 8;
    if (to - from <= 6) return;
    final end = mbcMix(from, to, ease(_M.easeOut, on));
    final ink = rgb(_M.ink, alpha * on);
    _line(canvas, from, cy - .5, end, cy - .5, ink, .8);
    canvas.drawCircle(Offset(end, cy - .5), 1.8, _fill..color = ink);
  }

  void _clock(Canvas canvas, double alpha) {
    canvas.drawPath(_clockPath!, _fill..color = rgb(_M.ink, alpha));
  }

  // MARK: chrome

  void _pill(Canvas c, MorphBubbleColumnStage room, ui.Image? avatar) {
    const w = 48.0;
    final x = room.width - _M.cardInset - 14 - w;
    final y = math.max(14.0, room.top - 40);
    final ink = Paint()..color = rgb(_M.ink);
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, 122),
        const Radius.circular(w / 2),
      ),
      ink,
    );
    final face = Rect.fromLTWH(x + 7, y + 7, 34, 34);
    c.save();
    c.clipPath(Path()..addOval(face));
    c.drawRect(face, Paint()..color = rgb(0x555555));
    if (avatar != null) {
      c.drawImageRect(
        avatar,
        Rect.fromLTWH(0, 0, avatar.width.toDouble(), avatar.height.toDouble()),
        face,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    c.restore();
    final g = textPainter(state.widget.greeting, _style(_tiny, _M.card, 1));
    paintBaseline(c, g, x + w / 2 - g.width / 2, y + 58);
    final cx = x + w / 2, cy = y + 93;
    c.drawCircle(Offset(cx, cy), 16, Paint()..color = rgb(_M.card));
    final bolt = Path()
      ..moveTo(cx + 1.6, cy - 8)
      ..lineTo(cx - 5, cy + 1.4)
      ..lineTo(cx - .4, cy + 1.4)
      ..lineTo(cx - 1.6, cy + 8)
      ..lineTo(cx + 5, cy - 1.4)
      ..lineTo(cx + .4, cy - 1.4)
      ..close();
    c.drawPath(bolt, ink);
  }

  void _rail(Canvas c, Rect card) {
    final cx = card.right - _M.notchDepth / 2;
    final top = card.top + card.height * _M.notchAt - _M.notchHeight / 2;
    final light = Paint()
      ..color = rgb(_M.onPage)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const a = 6.5, l = 3.2;
    final vy = top + 30;
    final v = Path();
    void poly(List<double> p) {
      v.moveTo(p[0], p[1]);
      for (var i = 2; i < p.length; i += 2) {
        v.lineTo(p[i], p[i + 1]);
      }
    }

    poly([cx - a, vy - a + l, cx - a, vy - a, cx - a + l, vy - a]);
    poly([cx + a - l, vy - a, cx + a, vy - a, cx + a, vy - a + l]);
    poly([cx + a, vy + a - l, cx + a, vy + a, cx + a - l, vy + a]);
    poly([cx - a + l, vy + a, cx - a, vy + a, cx - a, vy + a - l]);
    c.drawPath(v, light);
    final my = top + _M.notchHeight / 2;
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 6, my - 5, 12, 10),
        const Radius.circular(2),
      ),
      light,
    );
    c.drawLine(Offset(cx - 6, my - 1.5), Offset(cx + 6, my - 1.5), light);
    final ey = top + _M.notchHeight - 30;
    final door = Path()
      ..moveTo(cx + 1, ey - 6)
      ..lineTo(cx + 6, ey - 6)
      ..lineTo(cx + 6, ey + 6)
      ..lineTo(cx + 1, ey + 6)
      ..moveTo(cx - 6, ey)
      ..lineTo(cx + 2, ey)
      ..moveTo(cx - 1, ey - 3)
      ..lineTo(cx + 2, ey)
      ..lineTo(cx - 1, ey + 3);
    c.drawPath(door, light);
  }

  void _barStatic(Canvas c, MorphBubbleColumnStage room) {
    final top = _M.barTop(room);
    const left = _M.cardInset + 10;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(left, top, room.width - 2 * left, 56),
      const Radius.circular(18),
    );
    c.drawRRect(rect, Paint()..color = rgb(0xfbfbf8));
    c.drawRRect(
      rect.deflate(0),
      Paint()
        ..color = rgb(0xdcdcd5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    final ink = Paint()
      ..color = rgb(_M.ink)
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(left + 18, top + 24), Offset(left + 33, top + 24), ink);
    c.drawLine(Offset(left + 18, top + 30), Offset(left + 33, top + 30), ink);
    paintBaseline(
      c,
      textPainter('EXPLORE', _style(_label, _M.ink, 1)),
      left + 44,
      top + 30.5,
    );
    final x0 = _M.trackX0(room), x1 = _M.trackX1(room), y = _M.trackY(room);
    c.drawLine(Offset(x0, y), Offset(x1, y), ink..strokeWidth = .9);
    final fill = Paint()..color = rgb(_M.ink);
    for (final ex in [x0, x1]) {
      c.drawRect(Rect.fromLTWH(ex - 1, y - 5, 2, 10), fill);
      c.drawRect(Rect.fromLTWH(ex - 1.5, y - 11, 3, 3), fill);
      c.drawRect(Rect.fromLTWH(ex - 1.5, y + 8, 3, 3), fill);
    }
    paintBaseline(
      c,
      textPainter('ZOOM', _style(_tiny, _M.muted, 1)),
      x0,
      top + 46,
    );
  }

  void _barSlider(Canvas canvas, MorphBubbleColumnStage room, double zoom) {
    final top = _M.barTop(room);
    final x0 = _M.trackX0(room), x1 = _M.trackX1(room), y = _M.trackY(room);
    final at = mbcMix(x0, x1, zoom);
    final ink = rgb(_M.ink);
    _line(canvas, x0, y, at, y, ink, 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(at - 1.5, y - 10, 3, 20),
        const Radius.circular(1.5),
      ),
      _fill..color = ink,
    );
    final reading = '${mbcJsRound(10 + clamp01(zoom) * 80).toInt()} x';
    final p = textPainter(reading, _style(_label, _M.ink, 1));
    paintBaseline(canvas, p, x1 - p.width, top + 46);
  }

  // MARK: open photo

  void _figures(Canvas canvas, String text, double x, double y, Color color) {
    var left = x;
    _fill.color = color;
    for (var i = 0; i < text.length; i++) {
      final figure = _figureTable[text[i]];
      if (figure == null) continue;
      canvas
        ..save()
        ..translate(left, y)
        ..scale(_M.pixel)
        ..drawPath(figure.$1, _fill)
        ..restore();
      left += (figure.$2 + 1) * _M.pixel;
    }
  }

  void _details(
    Canvas canvas,
    MorphBubbleColumnStage room,
    Rect card,
    MorphBubbleColumnSite site,
    double alpha,
    double shown,
    double zoom,
    double now,
    bool still,
  ) {
    if (alpha <= .002) return;
    // A light shade at the top and the bottom keeps white type legible on a bright sky or ice.
    _fill
      ..color = Color.fromRGBO(0, 0, 0, alpha)
      ..shader = _shadeTop;
    canvas.drawRect(Rect.fromLTWH(card.left, card.top, card.width, 240), _fill);
    final low = _M.barTop(room) - 230;
    _fill.shader = _shadeLow;
    canvas.drawRect(
      Rect.fromLTWH(card.left, low, card.width, card.bottom - low),
      _fill,
    );
    _fill.shader = null;
    final ink = site.ink;

    // The heading types itself a character at a time behind a block cursor.
    var total = 0;
    for (final line in site.heading) {
      total += line.length;
    }
    final typed = still
        ? total
        : math.max(
            0,
            math.min(total, ((shown - _M.typeDelay) / _M.typeStep).floor()),
          );
    final x = card.left + 22;
    const lead = 29.0;
    final first = math.max(room.top, 50) + 76;
    var left = typed, cursorLine = 0, cursorCol = 0;
    for (var i = 0; i < site.heading.length; i++) {
      final line = site.heading[i];
      final n = math.min(line.length, left);
      if (n > 0)
        _text(
          canvas,
          line.substring(0, n),
          _heading,
          x,
          first + i * lead,
          ink,
          alpha,
        );
      cursorLine = i;
      cursorCol = n;
      if (n < line.length) break;
      left -= n;
    }
    final done = typed >= total;
    final blink = done ? (now * _M.cursorHz * 2).floor() % 2 == 0 : true;
    final advance = _advance('M', _heading);
    if (shown > _M.typeDelay - .2 && blink) {
      canvas.drawRect(
        Rect.fromLTWH(
          x + cursorCol * advance + 2,
          first + cursorLine * lead - 19,
          advance * .72,
          22,
        ),
        _fill..color = rgb(ink, alpha),
      );
    }

    // A target ring and its readout, pinned to the photo: it moves with the slider's zoom.
    final ring = clamp01((shown - 1.0) / .6);
    if (ring > 0) {
      final scale = 1 + _M.zoomPhoto * zoom;
      final rx =
          card.center.dx +
          (card.left + card.width * site.ringX - card.center.dx) * scale;
      final ry =
          card.center.dy +
          (card.top + card.height * site.ringY - card.center.dy) * scale;
      final grow = still ? 1.0 : ease(_M.easeOut, ring);
      final color = rgb(ink, alpha * ring);
      _stroke
        ..color = color
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      canvas.drawCircle(Offset(rx, ry), 12 + 8 * grow, _stroke);
      final turn = still ? 0.0 : now * 14 * math.pi / 180;
      for (var k = 0; k < 4; k++) {
        final a = k * math.pi / 2 + turn;
        final c = math.cos(a), s = math.sin(a);
        canvas.drawLine(
          Offset(rx + c * 25 * grow, ry + s * 25 * grow),
          Offset(rx + c * 31 * grow, ry + s * 31 * grow),
          _stroke,
        );
      }
      canvas.drawCircle(Offset(rx, ry), 1.8, _fill..color = color);
      final tagWidth = _advance(site.tag, _caption);
      _text(
        canvas,
        site.tag,
        _caption,
        rx - tagWidth / 2,
        ry + 52,
        ink,
        alpha * ring,
      );
    }

    // The reading counts up in big dot-matrix figures, with its caption below.
    if (shown > _M.countDelay - .3) {
      final count = still
          ? 1.0
          : ease(_M.easeOut, clamp01((shown - _M.countDelay) / _M.countTime));
      final value = mbcJsRound(site.value * count).toInt();
      final a = alpha * clamp01((shown - _M.countDelay + .3) / .3);
      final top = _M.barTop(room) - 124;
      _figures(canvas, '+$value', x, top, rgb(ink, a));
      final dots = (now * 2.5).floor() % 4;
      for (var i = 0; i < site.caption.length; i++) {
        final line = i == site.caption.length - 1
            ? site.caption[i] + '...'.substring(0, dots)
            : site.caption[i];
        _text(
          canvas,
          line,
          _caption,
          x,
          top + 7 * _M.pixel + 22 + i * 13,
          ink,
          a,
        );
      }
    }
    const hint = 'DRAG DOWN TO CLOSE';
    _text(
      canvas,
      hint,
      _label,
      card.right - 22 - _advance(hint, _label),
      _M.barTop(room) - 16,
      ink,
      alpha * .85,
    );
  }

  @override
  bool shouldRepaint(MorphBubbleColumnPainter old) => true;
}
