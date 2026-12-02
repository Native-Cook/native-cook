import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

// The two text motions of the carousel (HabitatMorphingText.kt and HabitatTextMotion.kt of the
// Kotlin twin, the Swift build's MorphingText and TextSwap), written as functions of time so a
// frozen frame and a live one draw the same:
// - the morph rewrites a headline: letters both strings share glide to their new place, the
//   others leave (up, right, shrink, blur, fade) and the new ones arrive one after another;
// - the swap blurs a value out drifting left while the next sharpens in from the right, scrubbed
//   by the carousel position itself.

const double _stagger = .022,
    _enterDelay = .110,
    _enterRise = 14,
    _exitUp = 12,
    _exitRight = 8;
const double _shrink = .7,
    _move = .26,
    _exit = .24,
    _glideDelay = .14,
    _glide = .32;
const double _centerRatio = .34, _blurRatio = .11;

double _inOutQuad(double t) {
  final x = hscClamp(t);
  return x < .5 ? 2 * x * x : 1 - (2 - 2 * x) * (2 - 2 * x) / 2;
}

/// Reanimated 4's default spring (damping 120, mass 4, stiffness 900): critical, w0 = 15.
double _enterSpring(double t) =>
    t <= 0 ? 0 : 1 - (1 + 15 * t) * math.exp(-15 * t);

class _Glyph {
  _Glyph(this.key, this.char, this.index, this.x, this.painter);
  final String key, char;
  final int index;
  final double x;
  final TextPainter painter;
}

/// One headline that morphs between [texts]: its size is fitted once to the widest of them.
class HscMorph {
  HscMorph({
    required this.texts,
    required double fontSize,
    required double tracking,
    required this.width,
    required this.height,
    required int color,
    required this.weight,
    double alpha = 1,
  }) {
    TextStyle style(double size) =>
        typeStyle(size, rgb(color, alpha), weight: weight);
    double advance(String text, double size) {
      var sum = 0.0;
      for (final c in text.runes) {
        sum += textPainter(String.fromCharCode(c), style(size)).width;
      }
      return sum;
    }

    var widest = 0.0;
    for (final t in texts) {
      widest = math.max(
        widest,
        advance(t, fontSize) + tracking * t.runes.length,
      );
    }
    final fitted = widest <= width || widest == 0
        ? fontSize
        : (fontSize * width / widest).floorToDouble();
    size = fitted;
    _tracking = tracking * fitted / fontSize;
    _style = style(fitted);
    _layouts = [for (final t in texts) _layout(t)];
  }

  final List<String> texts;
  final double width, height;
  final FontWeight weight;
  late final double size;
  late final double _tracking;
  late final TextStyle _style;
  late final List<List<_Glyph>> _layouts;

  List<_Glyph> _layout(String text) {
    final counts = <String, int>{};
    final chars = [for (final c in text.runes) String.fromCharCode(c)];
    var total = 0.0;
    for (final c in chars) {
      total += textPainter(c, _style).width;
    }
    var cursor = (width - (total + _tracking * chars.length)) / 2;
    final out = <_Glyph>[];
    for (var i = 0; i < chars.length; i++) {
      final c = chars[i];
      final n = counts[c] ?? 0;
      counts[c] = n + 1;
      final p = textPainter(c, _style);
      out.add(_Glyph('$c#$n', c, i, cursor, p));
      cursor += p.width + _tracking;
    }
    return out;
  }

  /// How long a morph runs (the last letter's entrance), in seconds.
  double get span =>
      _enterDelay +
      _layouts.map((l) => l.length).reduce(math.max) * _stagger +
      .7;

  /// Draws the morph from text [from] to text [to], [since] seconds after the change, in the box
  /// at [left], [top]. Settled ([from] == [to] or long after) it is the plain text.
  void paint(
    Canvas canvas,
    double left,
    double top,
    int from,
    int to,
    double since,
    bool reduced,
  ) {
    final baseline = top + height / 2 + size * _centerRatio;
    final next = _layouts[to];
    if (from == to || since >= span) {
      for (final g in next) {
        paintBaseline(canvas, g.painter, left + g.x, baseline);
      }
      return;
    }
    final old = _layouts[from];
    final rise = reduced ? 0.0 : _enterRise,
        up = reduced ? 0.0 : _exitUp,
        right = reduced ? 0.0 : _exitRight;
    final shrink = reduced ? 1.0 : _shrink;
    final blurMax = reduced ? 0.0 : size * _blurRatio;
    final stagger = reduced ? 0.0 : _stagger;
    for (final g in next) {
      _Glyph? before;
      for (final o in old) {
        if (o.key == g.key) before = o;
      }
      double x, settled, fade;
      if (before != null) {
        final glide = _inOutQuad(
          (since - (reduced ? 0 : _glideDelay)) / _glide,
        );
        x = before.x + (g.x - before.x) * glide;
        settled = 1;
        fade = 1;
      } else {
        final wait = reduced ? 0.0 : _enterDelay + g.index * stagger;
        x = g.x;
        settled = _enterSpring(since - wait);
        fade = _inOutQuad((since - wait) / _move);
      }
      _glyph(
        canvas,
        g,
        left + x,
        baseline,
        settled,
        fade,
        false,
        rise,
        up,
        right,
        shrink,
        blurMax,
      );
    }
    for (final o in old) {
      if (next.any((g) => g.key == o.key)) continue;
      final wait = o.index * stagger;
      final k = _inOutQuad((since - wait) / _exit);
      _glyph(
        canvas,
        o,
        left + o.x,
        baseline,
        1 - k,
        1 - k,
        true,
        rise,
        up,
        right,
        shrink,
        blurMax,
      );
    }
  }

  void _glyph(
    Canvas canvas,
    _Glyph g,
    double x,
    double baseline,
    double settled,
    double fade,
    bool leaving,
    double rise,
    double up,
    double right,
    double shrink,
    double blurMax,
  ) {
    if (fade <= .001) return;
    final away = 1 - settled;
    final dx = x + (leaving ? right * away : 0);
    final dy = (leaving ? -up : rise) * away;
    final scale = shrink + (1 - shrink) * settled;
    final w = g.painter.width;
    final pivot = Offset(dx + w / 2, baseline + dy - size * _centerRatio);
    final sigma = blurMax * (1 - fade);
    final bounds = Rect.fromLTWH(
      dx - w,
      baseline + dy - size * 1.2,
      w * 3,
      size * 1.8,
    );
    paintGroup(canvas, bounds, fade.clamp(0.0, 1.0), () {
      paintAbout(
        canvas,
        pivot,
        () => paintBaseline(canvas, g.painter, dx, baseline + dy),
        scale: scale,
      );
    }, blur: sigma < .25 ? 0 : sigma);
  }
}

/// The swap of one value among [count] (one per specimen) at carousel [position]: calls [draw]
/// for each value that shows, inside a layer with its opacity, blur and drift.
void hscSwap(
  Canvas canvas,
  Rect box,
  double position,
  int count,
  bool reduced,
  HscCrossing crossing,
  void Function(int index) draw,
) {
  if (reduced) {
    draw(hscRound(((position % count) + count) % count).toInt() % count);
    return;
  }
  crossing.set(position, count);
  final em = math.min(box.height * .8, 18.0);
  for (var index = 0; index < count; index++) {
    var u = 0.0, direction = 0;
    if (index == crossing.from) {
      u = crossing.erase;
      direction = -1;
    } else if (index == crossing.to && !crossing.settled) {
      u = crossing.type;
      direction = 1;
    }
    final eased = u * u * (3 - 2 * u);
    if (eased <= .001) continue;
    final k = (1 - eased) * (1 - eased);
    final blur = .16 * em * k;
    final shift = direction * .3 * em * k;
    if (eased >= .999) {
      draw(index);
      continue;
    }
    canvas
      ..save()
      ..translate(shift, 0);
    paintGroup(
      canvas,
      box.inflate(4),
      eased,
      () => draw(index),
      blur: blur < .25 ? 0 : blur,
    );
    canvas.restore();
  }
}

/// Text with SwiftUI's tracking at a point, [anchor] 0 left, .5 centre, 1 right, its line box
/// [line] tall with its top at [top] (centred leading).
TextPainter hscText(
  String text,
  double size,
  int color, {
  FontWeight weight = FontWeight.w400,
  double tracking = 0,
  bool tabular = false,
  double alpha = 1,
  double? width,
  double? line,
  TextAlign align = TextAlign.left,
  int? maxLines,
}) => textPainter(
  text,
  typeStyle(
    size,
    rgb(color, alpha),
    weight: weight,
    kerning: tracking,
    tabular: tabular,
    lineHeight: line,
  ),
  width: width,
  align: align,
  maxLines: maxLines,
);

/// Paints [p] with its box vertically centred in [top]..[top]+[height] and its [anchor] at [x].
void hscPaintCentred(
  Canvas canvas,
  TextPainter p,
  double x,
  double top,
  double height, {
  double anchor = 0,
}) => p.paint(
  canvas,
  Offset(x - anchor * p.width, top + (height - p.height) / 2),
);
