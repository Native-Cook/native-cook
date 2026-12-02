part of 'choose_your_ball.dart';

const _ink = Color(0xff101012);
const _cream = Color(0xfff3eddf);
const _gold = Color(0xffefce92);

class _PickerLayout {
  _PickerLayout(this.size, this.insets)
    : stage = ChooseYourBallMotion.stageSize(size.width, size.height),
      foot = size.height - math.max(insets.bottom, 14);

  static const stride = 40.0;
  final Size size;
  final EdgeInsets insets;
  final double stage, foot;

  double get headerY => math.max(insets.top, 12) + 12;
  double get stripY => foot - 24;
  Offset get hero => Offset(
    size.width / 2,
    size.height * ChooseYourBallMotion.centerHeightFraction,
  );
  double get wordSize =>
      math.min(82, size.width * .2) * (size.height < 740 ? .88 : 1);
  double get wordY => hero.dy - stage * .42 - wordSize * .6;
  Rect get button =>
      Rect.fromLTWH(18, foot - 112, math.max(0.0, size.width - 36), 56);

  double slotDistance(int slot, double offset) {
    final count = ballShells.length;
    final distance = (slot - offset) % count;
    return distance >= count / 2 ? distance - count : distance;
  }

  Offset thumbCenter(double slot) =>
      Offset(size.width / 2 + slot * stride, stripY);

  double thumbRadius(double distance) => 18 - 5 * clamp01(distance);

  double thumbAlpha(double distance) => distance <= 1
      ? 1 - .58 * distance
      : .42 * clamp01(1 - (distance - 1) / 2);

  int? target(Offset point, double offset) {
    if (button.contains(point)) return _equipTarget;
    if ((point.dy - stripY).abs() > 28) return null;
    int? result;
    var best = double.infinity;
    for (var i = 0; i < ballShells.length; i++) {
      final slot = slotDistance(i, offset);
      final distance = slot.abs();
      final delta = (point.dx - thumbCenter(slot).dx).abs();
      final reach = thumbRadius(distance) * 23 / 13;
      if (thumbAlpha(distance) >= .01 &&
          delta <= reach &&
          (point.dy - stripY).abs() <= reach &&
          delta < best) {
        best = delta;
        result = i;
      }
    }
    return result;
  }
}

class _StudioPainter extends CustomPainter {
  _StudioPainter(this.state, this.layout) : super(repaint: state.frames);

  final _ChooseYourBallState state;
  final _PickerLayout layout;

  @override
  bool shouldRepaint(_StudioPainter oldDelegate) => true;

  @override
  void paint(Canvas canvas, Size size) {
    final offset = state.motion.offset;
    final index = state.selected;
    final ball = ballShells[index];
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    _ground(canvas, size, offset);
    _furniture(canvas, size, ball);
    _wordmark(canvas, size, ball);
    _shadow(canvas, layout.hero.translate(0, layout.stage * .36), layout.stage);
    final tilt = state.motion.tilt.clamp(-1, 1) * 25 * math.pi / 180;
    _shell(
      canvas,
      0,
      index,
      layout.hero,
      layout.stage * .369,
      tilt,
      state.motion.yaw,
      1,
    );
    _button(canvas, ball);

    var shader = 1;
    for (var i = 0; i < ballShells.length; i++) {
      final slot = layout.slotDistance(i, offset);
      final opacity = layout.thumbAlpha(slot.abs());
      if (opacity < .01) continue;
      final center = layout.thumbCenter(slot);
      _shell(
        canvas,
        shader++,
        i,
        center,
        layout.thumbRadius(slot.abs()),
        0,
        0,
        opacity,
      );
    }
    canvas.restore();
  }

  void _ground(Canvas c, Size size, double offset) {
    final low = offset.floor();
    final a = rgb(ballShells[low % ballShells.length].base);
    final b = rgb(ballShells[(low + 1) % ballShells.length].base);
    final t = offset - low;
    double blend(double a, double b) {
      final aa = math.pow(a, 2.2);
      return math.pow(aa + (math.pow(b, 2.2) - aa) * t, 1 / 2.2).toDouble();
    }

    final tint = Color.from(
      alpha: 1,
      red: blend(a.r, b.r),
      green: blend(a.g, b.g),
      blue: blend(a.b, b.b),
    );
    final middle = Color.lerp(_ink, tint, .75)!;
    c.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, size.height),
          [
            Color.lerp(middle, _ink, .55)!,
            middle,
            Color.lerp(middle, _ink, .42)!,
            _ink,
            _ink,
          ],
          const [0, .32, .74, .92, 1],
        ),
    );
    final halo = layout.hero.translate(
      -layout.stage * .23,
      -layout.stage * .15,
    );
    c.drawCircle(
      halo,
      layout.stage * .66,
      Paint()
        ..shader = ui.Gradient.radial(halo, layout.stage * .66, [
          tint.withValues(alpha: .38),
          tint.withValues(alpha: 0),
        ]),
    );
  }

  void _furniture(Canvas c, Size size, BallShell shell) {
    final pos = layout.headerY;
    _label(c, 'YOUR BELT', Offset(18, pos), 9, _gold, anchor: 0, tracking: 1.9);
    final number = (state.selected + 1).toString().padLeft(2, '0');
    _label(
      c,
      '$number / ${ballShells.length}',
      Offset(size.width - 18, pos),
      10,
      _cream.withValues(alpha: .5),
      anchor: 1,
      tracking: 1.2,
    );

    final style = typeStyle(9, _cream, weight: FontWeight.w800, kerning: .9);
    final text = textPainter(shell.finish, style);
    final center = Offset(size.width / 2, layout.button.top - 25);
    final chip = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: text.width + 24, height: 24),
      const Radius.circular(12),
    );
    c.drawRRect(chip, Paint()..color = const Color(0x18ffffff));
    c.drawRRect(
      chip,
      Paint()
        ..color = const Color(0x32ffffff)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    text.paint(c, center - Offset(text.width / 2, text.height / 2));
  }

  void _wordmark(Canvas c, Size size, BallShell shell) {
    final at = state.now - state.labelAt;
    final position = Offset(size.width / 2, layout.wordY);
    final wordSize = layout.wordSize;
    final font = typeStyle(
      wordSize,
      _cream,
      weight: FontWeight.w900,
      kerning: -1.7,
    );
    if (state.reducedMotion || at >= _labelDuration) {
      _word(c, shell.name, position, font, size.width - 28);
    } else {
      _word(
        c,
        ballShells[state.previous].name,
        position,
        font,
        size.width - 28,
        at: at,
        leaving: true,
      );
      _word(
        c,
        shell.name,
        position,
        font,
        size.width - 28,
        at: at,
        leaving: false,
      );
    }
    _label(
      c,
      'BALL',
      position.translate(0, wordSize * .75),
      wordSize * .8,
      _cream.withValues(alpha: .20),
      tracking: -2,
    );
  }

  void _word(
    Canvas c,
    String word,
    Offset position,
    TextStyle font,
    double maximum, {
    double? at,
    bool leaving = false,
  }) {
    final all = textPainter(word, font);
    final scale = math.min(1.0, maximum / math.max(1, all.width));
    c
      ..save()
      ..translate(position.dx, position.dy)
      ..scale(scale);
    if (at == null) {
      all.paint(c, Offset(-all.width / 2, -all.height / 2));
    } else {
      var x = -all.width / 2;
      for (var i = 0; i < word.length; i++) {
        final glyph = textPainter(word[i], font);
        final local = at - i * .022;
        final t = smoothstep(leaving ? local / .24 : (local - .11) / .26);
        final alpha = leaving ? 1 - t : t;
        final dx = leaving ? 8 * t : 0.0;
        final dy = leaving ? -12 * t : 14 * (1 - t);
        final pos = Offset(x + dx, -glyph.height / 2 + dy);
        paintGroup(
          c,
          pos & glyph.size,
          alpha,
          () => glyph.paint(c, pos),
          blur: (1 - alpha) * 3.5,
        );
        x += glyph.width;
      }
    }
    c.restore();
  }

  void _shadow(Canvas c, Offset at, double stage) {
    c
      ..save()
      ..translate(at.dx, at.dy)
      ..scale(1, .085);
    c.drawCircle(
      Offset.zero,
      stage * .36,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          stage * .36,
          const [Color(0x92000000), Color(0x36000000), Color(0x00000000)],
          const [0, .5, 1],
        ),
    );
    c.restore();
  }

  void _shell(
    Canvas c,
    int shaderIndex,
    int slot,
    Offset center,
    double radius,
    double tilt,
    double yaw,
    double alpha,
  ) {
    final ball = ballShells[slot];
    final rect = Rect.fromCircle(center: center, radius: radius + 1);
    if (state._shaders.isEmpty) {
      c.drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            center.translate(-radius * .3, -radius * .3),
            radius * 1.35,
            [
              rgb(ball.enamel, alpha),
              rgb(ball.base, alpha),
              _ink.withValues(alpha: alpha),
            ],
            const [0, .68, 1],
          ),
      );
      return;
    }
    final shader = state._shaders[shaderIndex];
    shader
      ..setFloat(0, center.dx)
      ..setFloat(1, center.dy)
      ..setFloat(2, radius)
      ..setFloat(3, tilt)
      ..setFloat(4, yaw)
      ..setFloat(5, ball.pattern.toDouble())
      ..setFloat(6, slot.toDouble())
      ..setFloat(7, alpha);
    _color(shader, 8, ball.base);
    _color(shader, 12, ball.enamel);
    _color(shader, 16, ball.inlay);
    c.drawRect(rect, Paint()..shader = shader);
  }

  void _color(ui.FragmentShader shader, int offset, int hex) {
    shader
      ..setFloat(offset, ((hex >> 16) & 255) / 255)
      ..setFloat(offset + 1, ((hex >> 8) & 255) / 255)
      ..setFloat(offset + 2, (hex & 255) / 255)
      ..setFloat(offset + 3, 1);
  }

  void _button(Canvas c, BallShell shell) {
    final rect = layout.button;
    final press = state.press;
    final shape = RRect.fromRectAndRadius(rect, const Radius.circular(17));
    paintAbout(c, rect.center, () {
      c.drawRRect(
        shape,
        Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            [
              Color.lerp(_cream, _gold, .12 + .12 * press)!,
              _gold,
              const Color(0xffcfa872),
            ],
            const [0, .52, 1],
          ),
      );
      c.drawRRect(
        shape.deflate(.8),
        Paint()
          ..color = const Color(0x82fff8e2)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8,
      );
      final at = rect.center;
      final t = state.reducedMotion
          ? 1.0
          : clamp01(
              spring(
                0,
                1,
                state.now - state.labelAt,
                stiffness: springStiffness(.4),
                damping: .6,
              ),
            );
      c.save();
      c.clipRRect(shape);
      if (t < .999) {
        paintGroup(
          c,
          rect,
          1 - t,
          () => _label(
            c,
            'EQUIP ${ballShells[state.previous].name}',
            at.translate(0, -16 * t),
            12,
            _ink,
            tracking: 1.25,
          ),
        );
      }
      paintGroup(
        c,
        rect,
        t,
        () => _label(
          c,
          'EQUIP ${shell.name}',
          at.translate(0, 16 * (1 - t)),
          12,
          _ink,
          tracking: 1.25,
        ),
      );
      c.restore();
      final arrow = Offset(rect.left + 25, rect.center.dy);
      final ink = Paint()
        ..color = _ink
        ..strokeWidth = 1.6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      c.drawLine(arrow.translate(-5, 0), arrow.translate(5, 0), ink);
      c.drawPath(
        Path()
          ..moveTo(arrow.dx + 1, arrow.dy - 4)
          ..lineTo(arrow.dx + 5, arrow.dy)
          ..lineTo(arrow.dx + 1, arrow.dy + 4),
        ink,
      );
    }, scale: 1 - .025 * press);
  }

  void _label(
    Canvas c,
    String value,
    Offset center,
    double size,
    Color color, {
    double anchor = .5,
    double tracking = 0,
  }) {
    final text = textPainter(
      value,
      typeStyle(size, color, weight: FontWeight.w900, kerning: tracking),
    );
    text.paint(c, center - Offset(text.width * anchor, text.height / 2));
  }
}
