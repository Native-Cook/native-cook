part of 'ember_glow_story.dart';

const _background = Color(0xff010200);
const _amber = Color(0xffe0a21a);
const _white = Color(0xffffffff);
const _lit = Color(0xf2ffffff);

enum _Glyph { clock, bolt, figure, calendar, lock }

class _Word {
  const _Word(
    this.text, {
    this.glyph,
    this.key = -1,
    this.was = false,
    this.italic = false,
    this.glue = false,
  });
  final String text;
  final _Glyph? glyph;
  final int key;
  final bool was, italic, glue;
}

class _Page {
  const _Page(this.lines, this.glow, {this.keeps = 0, this.amber = false});
  final List<List<_Word>> lines;
  final int glow, keeps;
  final bool amber;

  String get text => lines
      .map(
        (line) => line
            .where((word) => word.text.isNotEmpty)
            .map((word) => word.text)
            .join(' ')
            .replaceAll(' ,', ','),
      )
      .join(' ');

  int get freshWords => lines.fold(-keeps, (n, line) => n + line.length);
}

const _pages = [
  _Page([
    [_Word('Industrial')],
    [_Word('revolution'), _Word('made')],
    [_Word('us'), _Word('plan'), _Word('around')],
    [
      _Word('the'),
      _Word('', glyph: _Glyph.clock, key: 0),
      _Word('clock', key: 0),
    ],
  ], 0),
  _Page([
    [_Word('But'), _Word('every'), _Word('person')],
    [_Word('has'), _Word('their'), _Word('own')],
    [
      _Word('unique'),
      _Word('', glyph: _Glyph.bolt, key: 0),
      _Word('energy', key: 0),
    ],
    [_Word('rhythm', key: 1)],
  ], 1),
  _Page(
    [
      [_Word('But'), _Word('every'), _Word('person')],
      [_Word('has'), _Word('their'), _Word('own')],
      [
        _Word('unique'),
        _Word('', glyph: _Glyph.bolt, was: true),
        _Word('energy', was: true),
      ],
      [
        _Word('rhythm', was: true),
        _Word(',', key: 0, glue: true),
        _Word('and', key: 0),
        _Word('it’s', key: 0),
      ],
      [
        _Word('not', key: 1, italic: true),
        _Word('random', key: 1, italic: true),
        _Word('it’s', key: 2),
        _Word('a', key: 2),
      ],
      [_Word('predictable')],
      [_Word('biology', key: 3)],
    ],
    1,
    keeps: 10,
    amber: true,
  ),
  _Page([
    [_Word('Unlock'), _Word('your'), _Word('full')],
    [_Word('potential'), _Word('by'), _Word('pairing')],
    [
      _Word('your'),
      _Word('', glyph: _Glyph.figure, key: 0),
      _Word('biology', key: 0),
      _Word('and'),
    ],
    [_Word('', glyph: _Glyph.calendar, key: 1), _Word('schedule', key: 1)],
  ], 2),
];

class _Glow {
  const _Glow(this.tint, this.stops, this.hot, this.rim, this.radii, this.mute);
  final List<int> tint;
  final List<double> stops;
  final int hot, rim, mute;
  final Offset radii;
}

const _glows = [
  _Glow(
    [0x010200, 0x0c0706, 0x160b0a, 0x24130f],
    [.68, .8, .9, 1],
    0xe4ccc4,
    0x8a5a4c,
    Offset(150, 46),
    0x8e8a84,
  ),
  _Glow(
    [0x010200, 0x101a06, 0x1a3a13, 0x264c01, 0x3a6a08],
    [.57, .65, .75, .82, 1],
    0x9bd12f,
    0x508131,
    Offset(210, 120),
    0x8c936e,
  ),
  _Glow(
    [0x010200, 0x2b0d12, 0x3c000d, 0x510013],
    [.62, .7, .81, 1],
    0xe8621a,
    0xa3180f,
    Offset(210, 105),
    0x9c7f7c,
  ),
];

typedef _WordPose = ({
  double alpha,
  double y,
  double lit,
  double flash,
  double pop,
});

_WordPose _wordPose(
  _Word word,
  int order,
  int count,
  double elapsed, {
  required bool forward,
  required bool still,
}) {
  if (!forward) {
    return (alpha: 1, y: 0, lit: word.key >= 0 ? 1 : 0, flash: 0, pop: 1);
  }
  if (order < 0) {
    return (
      alpha: 1,
      y: 0,
      lit: word.was ? 1 - _smooth(elapsed, 0, .3) : 0,
      flash: 0,
      pop: 1,
    );
  }
  final shown = _out((elapsed - .3 - (still ? 0 : order * .06)) / .25);
  final due = .45 + count * .06 + word.key * .3;
  final lit = word.key < 0 ? 0.0 : _smooth(elapsed, due, due + .25);
  return (
    alpha: shown,
    y: still ? 0 : 8 * (1 - shown),
    lit: lit,
    flash: still ? 0 : lit * (1 - _smooth(elapsed, due + .25, due + .75)),
    pop: still || word.key < 0
        ? 1
        : .8 +
              .2 * lit +
              .15 * math.sin(math.pi * clamp01((elapsed - due) / .35)),
  );
}

class _StoryPainter extends CustomPainter {
  _StoryPainter(this.state, this.buttonBottom) : super(repaint: state._frames);

  final _EmberGlowStoryState state;
  final double buttonBottom;

  @override
  bool shouldRepaint(covariant _StoryPainter oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final scene = state._visibleScene;
    final widget = state.widget;
    final t = widget.previewTime == null
        ? state.now
        : widget.previewTime! % EmberGlowStory.loop;
    final still = state.reducedMotion;
    final elapsed = t - scene.at;
    final press = state._visiblePress;
    final pressed = _pressAt(press, t);
    final bounds = Offset.zero & size;
    final fit = math.min(1.1, size.width / 393);

    canvas
      ..save()
      ..clipRect(bounds)
      ..drawRect(bounds, Paint()..color = _background);
    _paintGlow(canvas, size, scene, elapsed, t, press, pressed, still);

    final bottom = size.height - buttonBottom - 54 - 38;
    for (var index = 0; index < _pages.length; index++) {
      final page = _pages[index];
      final forward = scene.how == _Arrival.forward;
      double alpha;
      double shift;
      if (index == scene.page) {
        if (forward) {
          final rise = page.keeps > 0 && scene.from == index - 1
              ? (page.lines.length - _pages[index - 1].lines.length) * 43 * fit
              : 0.0;
          alpha = elapsed < 0 && rise > 0 ? 0 : 1;
          shift = rise * (1 - _inOut(elapsed / .5));
        } else {
          final delay = scene.how == _Arrival.flooded ? _returnTime - .35 : .3;
          alpha = _out((elapsed - delay) / .35);
          shift = 8 * (1 - alpha);
        }
      } else if (index == scene.from &&
          !(forward &&
              scene.page == index + 1 &&
              _pages[scene.page].keeps > 0)) {
        final progress = clamp01(elapsed / .3);
        final leave = progress * progress;
        alpha = 1 - leave;
        shift =
            (scene.page < scene.from && scene.how == _Arrival.whole
                ? 20
                : -20) *
            leave;
      } else {
        continue;
      }
      if (alpha <= .001) continue;
      paintGroup(canvas, bounds, alpha, () {
        _paintPage(
          canvas,
          page,
          fit,
          bottom + (still ? 0 : shift),
          elapsed,
          forward: forward && index == scene.page,
          still: still,
        );
      });
    }

    final rect = Rect.fromLTWH(
      28,
      size.height - buttonBottom - 54,
      size.width - 56,
      54,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(27)),
      Paint()..color = _white.withValues(alpha: .06 + .085 * pressed),
    );
    final last = _pages.length - 1;
    final done = scene.page == last
        ? _smooth(elapsed, .2, .5)
        : scene.from == last
        ? 1 - _smooth(elapsed, 0, .25)
        : 0.0;
    if (done < .999) {
      _centerText(canvas, widget.nextLabel, rect.center, _white, 16, 1 - done);
    }
    if (done > .001) {
      final text = textPainter(
        widget.doneLabel,
        typeStyle(16, _white, weight: FontWeight.w600),
      );
      final x = rect.center.dx - (text.width + 20) / 2;
      paintGroup(canvas, rect, done, () {
        _paintGlyph(
          canvas,
          _Glyph.lock,
          Offset(x + 7, rect.center.dy),
          14 * (still ? 1 : .6 + .4 * done),
          _white,
        );
        text.paint(canvas, Offset(x + 20, rect.center.dy - text.height / 2));
      });
    }
    canvas.restore();
  }

  void _paintGlow(
    Canvas canvas,
    Size size,
    _Scene scene,
    double elapsed,
    double t,
    _Press press,
    double pressed,
    bool still,
  ) {
    final breathing = still ? .5 : .5 - .5 * math.cos(t / 2.2 * 2 * math.pi);
    final drift = still ? 0.0 : 15 * math.sin(t / 5.5 * 2 * math.pi);
    final home = size.width * .6 + drift;
    final x = home + (press.x - home) * pressed;
    final light = .6 + .17 * breathing + .23 * pressed;
    final glow = _pages[scene.page].glow;
    final before = _pages[scene.from].glow;
    final flooded = scene.how == _Arrival.flooded;
    final arrived = _smooth(elapsed, flooded ? .5 : 0, .8);
    final left = flooded ? 1 - _smooth(elapsed, .3, .55) : 1 - arrived;
    final lift = still || scene.how != _Arrival.forward
        ? 0.0
        : 80 * _smooth(elapsed, 0, .18) * (1 - _out(elapsed / .9));
    final h = size.height;

    for (var i = 0; i < _glows.length; i++) {
      final alpha = glow == before
          ? (i == glow ? 1.0 : 0.0)
          : i == glow
          ? arrived
          : i == before
          ? left
          : 0.0;
      if (alpha <= .001) continue;
      final palette = _glows[i];
      final stretch = !still && flooded && i == before && i != glow
          ? 1 + 2.4 * _out(elapsed / .35)
          : 1.0;
      canvas
        ..save()
        ..translate(0, h)
        ..scale(1, stretch)
        ..translate(0, -h - lift);
      final top = palette.stops.first;
      final from = h * top;
      canvas.drawRect(
        Rect.fromLTRB(0, from, size.width, h + 120),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset(0, from),
            Offset(0, h),
            [for (final color in palette.tint) rgb(color, alpha)],
            [for (final stop in palette.stops) (stop - top) / (1 - top)],
          ),
      );
      _ellipse(
        canvas,
        Offset(x, h + palette.radii.dy * .15),
        palette.radii,
        rgb(palette.hot),
        rgb(palette.rim),
        alpha * light,
      );
      canvas.restore();
    }

    final amber = _pages[scene.page].amber
        ? (scene.how == _Arrival.forward ? _smooth(elapsed, 1, 1.8) : arrived)
        : _pages[scene.from].amber
        ? 1 - _smooth(elapsed, .2, .8)
        : 0.0;
    if (amber > .001) {
      _ellipse(
        canvas,
        Offset(x + 40, h + 46 * .15 - lift),
        const Offset(90, 46),
        _amber,
        _amber,
        amber * light,
      );
    }
  }

  void _ellipse(
    Canvas canvas,
    Offset center,
    Offset radii,
    Color middle,
    Color rim,
    double alpha,
  ) {
    canvas
      ..save()
      ..translate(center.dx, center.dy)
      ..scale(radii.dx, radii.dy);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          1,
          [
            middle.withValues(alpha: alpha),
            middle.withValues(alpha: .7 * alpha),
            rim.withValues(alpha: .35 * alpha),
            rim.withValues(alpha: .08 * alpha),
            rim.withValues(alpha: 0),
          ],
          const [0, .3, .6, .85, 1],
        ),
    );
    canvas.restore();
  }

  void _paintPage(
    Canvas canvas,
    _Page page,
    double fit,
    double bottom,
    double elapsed, {
    required bool forward,
    required bool still,
  }) {
    final glow = _glows[page.glow];
    final line = 43 * fit;
    final count = page.freshWords;
    var order = -page.keeps;
    var y = bottom - (page.lines.length - .5) * line;
    for (final row in page.lines) {
      var x = 40 * fit;
      for (var column = 0; column < row.length; column++) {
        final word = row[column];
        if (column > 0 && !word.glue) x += 7.5 * fit;
        final pose = _wordPose(
          word,
          order++,
          count,
          elapsed,
          forward: forward,
          still: still,
        );
        final glyph = word.glyph;
        final style =
            typeStyle(
              30 * fit,
              rgb(glow.mute),
              weight: FontWeight.w700,
              kerning: -.3,
            ).copyWith(
              fontStyle: word.italic ? FontStyle.italic : FontStyle.normal,
            );
        final base = glyph == null ? textPainter(word.text, style) : null;
        final width = base?.width ?? 26 * fit;
        final center = Offset(x + width / 2, y + pose.y);
        if (pose.alpha > .001) {
          final bounds = Rect.fromCenter(
            center: center,
            width: width,
            height: line,
          ).inflate(36);
          paintGroup(canvas, bounds, pose.alpha, () {
            if (glyph != null) {
              _paintGlyph(
                canvas,
                glyph,
                center,
                21 * fit * pose.pop,
                rgb(glow.mute),
              );
              if (pose.lit > .001) {
                if (pose.flash > .001) {
                  paintGroup(canvas, bounds, pose.flash, () {
                    _paintGlyph(
                      canvas,
                      glyph,
                      center,
                      21 * fit * pose.pop,
                      rgb(glow.hot),
                    );
                  }, blur: 6);
                }
                _paintGlyph(
                  canvas,
                  glyph,
                  center,
                  21 * fit * pose.pop,
                  _lit.withValues(alpha: _lit.a * pose.lit),
                );
              }
            } else {
              final offset = Offset(x, center.dy - base!.height / 2);
              base.paint(canvas, offset);
              if (pose.lit > .001) {
                if (pose.flash > .001) {
                  final halo = textPainter(
                    word.text,
                    style.copyWith(color: rgb(glow.hot)),
                  );
                  paintGroup(canvas, bounds, pose.flash * pose.lit, () {
                    halo.paint(canvas, offset);
                  }, blur: 6);
                }
                final lit = textPainter(word.text, style.copyWith(color: _lit));
                paintGroup(
                  canvas,
                  bounds,
                  pose.lit,
                  () => lit.paint(canvas, offset),
                );
              }
            }
          });
        }
        x += width;
      }
      y += line;
    }
  }

  void _centerText(
    Canvas canvas,
    String label,
    Offset at,
    Color color,
    double size,
    double alpha,
  ) {
    final text = textPainter(
      label,
      typeStyle(size, color, weight: FontWeight.w600),
    );
    final bounds = Rect.fromCenter(
      center: at,
      width: text.width,
      height: text.height,
    );
    paintGroup(canvas, bounds, alpha, () => text.paint(canvas, bounds.topLeft));
  }

  void _paintGlyph(
    Canvas canvas,
    _Glyph kind,
    Offset at,
    double size,
    Color color,
  ) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(size / 24);
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    final solid = Paint()..color = color;
    switch (kind) {
      case _Glyph.clock:
        canvas.drawCircle(Offset.zero, 9, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(0, -5)
            ..lineTo(0, 0)
            ..lineTo(3.5, 2.5),
          stroke,
        );
      case _Glyph.bolt:
        canvas.drawPath(
          Path()
            ..moveTo(2, -11)
            ..lineTo(-7, 1)
            ..lineTo(-1, 1)
            ..lineTo(-2, 11)
            ..lineTo(7, -2)
            ..lineTo(1, -2)
            ..close(),
          solid,
        );
      case _Glyph.figure:
        canvas.drawCircle(const Offset(0, -8), 2.5, solid);
        canvas.drawPath(
          Path()
            ..moveTo(-8, -4)
            ..quadraticBezierTo(0, -2, 8, -4)
            ..moveTo(0, -3)
            ..lineTo(0, 3)
            ..lineTo(-4, 10)
            ..moveTo(0, 3)
            ..lineTo(4, 10),
          stroke,
        );
      case _Glyph.calendar:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-9, -7, 9, 9),
            const Radius.circular(2),
          ),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(-4.5, -10)
            ..lineTo(-4.5, -5)
            ..moveTo(4.5, -10)
            ..lineTo(4.5, -5)
            ..moveTo(-8, -2)
            ..lineTo(8, -2),
          stroke,
        );
        for (final x in [-4.0, 0.0, 4.0]) {
          canvas.drawCircle(Offset(x, 2), .9, solid);
          canvas.drawCircle(Offset(x, 5.5), .9, solid);
        }
      case _Glyph.lock:
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-8, -1, 8, 10),
            const Radius.circular(2.3),
          ),
          solid,
        );
        canvas.drawPath(
          Path()
            ..moveTo(-4.5, -1)
            ..lineTo(-4.5, -5)
            ..cubicTo(-4.5, -12, 4.5, -12, 4.5, -6),
          stroke,
        );
    }
    canvas.restore();
  }
}
