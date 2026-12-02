import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';

import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'machine.dart';
import 'motion.dart';
import 'uniforms.dart';

// What the Swift build draws over its Metal shell (UIKit labels, portrait layers, pillow labels,
// receipts, the hint), painted in design points under one `scale(u)`.

/// Copy of the English strings file.
abstract final class AuraWords {
  static const balance = 'YOUR BALANCE';
  static const after = 'BALANCE AFTER';
  static const account = 'Account details';
  static const last = 'Last transaction';
  static const all = 'View all';
  static const allAccessible = 'View all transactions';
  static const now = 'Just now';
  static const actions = ['Settings', 'Swap', 'Receive', 'Send'];
  static const friendHint = 'Double tap to choose, then Send.';
  static const names = ['Kofi', 'Maya', 'Theo', 'Raj', 'Skye'];
  static const owner = 'Ana';
  static const title = 'Orbit Pro';
  static const date = 'Jan 17 · 20:12';

  /// (kind, sentence) of the hint under the widget.
  static (String, String) hint(AuraMachine m) {
    final d = m.drive;
    final name = d.chosen >= 0 ? names[d.chosen] : '';
    final sent = m.sent;
    if (sent != null)
      return ('sent', 'Sent \$${sent.cents ~/ 100} to ${names[sent.friend]}.');
    switch (d.phase) {
      case AuraPhase.sending:
        return ('sending', 'Sending \$${d.amount} to $name.');
      case AuraPhase.armed:
        return ('armed', 'Send, or pull to change the amount.');
      case AuraPhase.pulling:
        return d.amount > 0
            ? ('pulling', 'Let go to send \$${d.amount} to $name.')
            : ('idle-pull', 'Pull further, or let go to cancel.');
      case AuraPhase.rest:
        return ('rest', 'Pull a friend down to send.');
    }
  }
}

/// A line of text whose characters roll when they change, like SwiftUI's `.numericText()`
/// transition (the Kotlin build's per-character slide: 300 ms, fade 180 ms).
class AuraRoll {
  String text = '';
  final _olds = <String>[], _news = <String>[];
  final _starts = <double>[], _dirs = <double>[];

  /// Sets the text at [ms]; with [animate] false the change is immediate.
  void set(String next, double ms, {bool animate = true}) {
    if (next == text) return;
    final n = math.max(next.length, text.length);
    while (_news.length < n) {
      _olds.add('');
      _news.add('');
      _starts.add(-1e9);
      _dirs.add(1);
    }
    for (var i = 0; i < n; i++) {
      final now = i < next.length ? next[next.length - 1 - i] : '';
      final was = i < text.length ? text[text.length - 1 - i] : '';
      if (now == was) continue;
      _olds[i] = was;
      _news[i] = now;
      _starts[i] = animate ? ms : -1e9;
      _dirs[i] = now.compareTo(was) > 0 ? 1 : -1;
    }
    for (var i = n; i < _news.length; i++) {
      _news[i] = '';
      _olds[i] = '';
    }
    text = next;
  }

  bool animating(double ms) {
    for (var i = 0; i < text.length && i < _starts.length; i++) {
      if (ms - _starts[i] < AuraFlow.rollDuration) return true;
    }
    return false;
  }

  double width(TextStyle style) {
    var w = 0.0;
    for (var i = 0; i < text.length; i++) {
      w += textPainter(text[i], style).width;
    }
    return w;
  }

  /// Paints the line with its left edge at [x] and its middle at [cy].
  void paint(Canvas canvas, TextStyle style, double x, double cy, double ms) {
    final n = text.length;
    if (n == 0) return;
    final h = textPainter(text[0], style).height;
    var clipped = false;
    var at = x;
    for (var j = 0; j < n; j++) {
      final i = n - 1 - j;
      final glyph = textPainter(text[j], style);
      final since = ms - _starts[i];
      if (since >= AuraFlow.rollDuration || since < 0) {
        glyph.paint(canvas, Offset(at, cy - glyph.height / 2));
      } else {
        if (!clipped) {
          clipped = true;
          canvas
            ..save()
            ..clipRect(
              Rect.fromLTRB(x - 100, cy - h / 2, x + 2000, cy + h / 2),
            );
        }
        final e = auraBezier(since / AuraFlow.rollDuration);
        final fade = auraClamp(since / AuraFlow.rollFade);
        final dir = _dirs[i];
        _glyph(
          canvas,
          glyph,
          at,
          cy - glyph.height / 2 + dir * h * (1 - e),
          fade,
        );
        final old = _olds[i];
        if (old.isNotEmpty) {
          final gone = textPainter(old, style);
          _glyph(
            canvas,
            gone,
            at,
            cy - gone.height / 2 - dir * h * e,
            1 - fade,
          );
        }
      }
      at += glyph.width;
    }
    if (clipped) canvas.restore();
  }

  static final _layer = Paint();

  static void _glyph(
    Canvas canvas,
    TextPainter p,
    double x,
    double y,
    double alpha,
  ) {
    if (alpha <= .001) return;
    if (alpha >= .999) return p.paint(canvas, Offset(x, y));
    canvas.saveLayer(
      Rect.fromLTWH(x - 2, y - 2, p.width + 4, p.height + 4),
      _layer..color = Color.fromRGBO(255, 255, 255, alpha),
    );
    p.paint(canvas, Offset(x, y));
    canvas.restore();
  }
}

/// Where the widget sits on the screen.
class AuraLayout {
  AuraLayout(Size size, EdgeInsets padding) {
    width = auraWidth(size.width);
    x = ((size.width - width) / 2).floorToDouble();
    final safe = size.height - padding.top - padding.bottom;
    y = padding.top + ((safe - width) / 2 - AuraDesign.lift).roundToDouble();
    u = width / AuraDesign.design;
  }

  late final double width, x, y, u;

  Rect get card => Rect.fromLTWH(x, y, width, width);

  /// A design-point rect of the card, in screen points.
  Rect rect(double l, double t, double w, double h) =>
      Rect.fromLTWH(x + l * u, y + t * u, w * u, h * u);
}

/// The stationary page: its lamps follow the layout only.
class AuraPagePainter extends CustomPainter {
  AuraPagePainter(this.program, this.layout, this.pixelRatio);

  final ui.FragmentProgram? program;
  final AuraLayout layout;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = rgb(AuraTone.page));
    final p = program;
    if (p == null) return;
    final shader = p.fragmentShader();
    setPageUniforms(shader, layout.x, layout.y, layout.width, pixelRatio);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
    shader.dispose();
  }

  @override
  bool shouldRepaint(AuraPagePainter old) =>
      old.program != program ||
      old.layout.card != layout.card ||
      old.pixelRatio != pixelRatio;
}

/// The look the card painter reads each frame (filled by the State's tick).
class AuraLook {
  double ms = 0;
  final balance = AuraRoll();
  final amount = AuraRoll();
  String hintKind = 'rest',
      hint = 'Pull a friend down to send.',
      hintBefore = '';
  double hintAt = -1e9;
  double textScale = 1;

  double hintFade(double ms) => auraBezier((ms - hintAt) / AuraFlow.hintFade);
}

class AuraCardPainter extends CustomPainter {
  AuraCardPainter({
    required Listenable repaint,
    required this.machine,
    required this.look,
    required this.layout,
    required this.shell,
    required this.uniforms,
    required this.images,
  }) : super(repaint: repaint);

  final AuraMachine machine;
  final AuraLook look;
  final AuraLayout layout;
  final ui.FragmentShader? shell;
  final AuraShellUniforms? uniforms;
  final List<ui.Image>? images;

  static final _shellPaint = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _fill = Paint();
  static final _line = Paint()..style = PaintingStyle.stroke;
  static final _layer = Paint();
  static final _clip = Path()..fillType = PathFillType.evenOdd;
  static final _pose = AuraPose();
  static final _send = AuraSendPose();
  static final _moments = AuraMoments();
  static final _frames = AuraActionFrames();
  static ui.Gradient? _pearl;
  static double _pearlU = -1;

  static const _white = Color(0xFFFFFFFF);
  static final _sub = rgb(0xFFFFFF, .62);

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout, u = l.u, d = machine.drive;
    final s = shell, f = uniforms;
    if (s != null && f != null) {
      f.update(d);
      f.apply(s);
      _shellPaint
        ..shader = s
        ..color = _white;
      canvas
        ..save()
        ..translate(l.x - AuraDesign.bleed, l.y - AuraDesign.bleed)
        ..drawRect(
          Rect.fromLTWH(
            0,
            0,
            l.width + 2 * AuraDesign.bleed,
            l.width + 2 * AuraDesign.bleed,
          ),
          _shellPaint,
        )
        ..restore();
    }
    final shown = d.shown.value;
    canvas
      ..save()
      ..translate(l.x, l.y)
      ..scale(u);
    paintGroup(
      canvas,
      const Rect.fromLTWH(-20, -20, 402, 402),
      shown,
      () => _content(canvas, u),
    );
    canvas.restore();
    _hint(canvas, shown);
  }

  TextStyle _style(
    double size, {
    FontWeight? weight,
    double kerning = AuraDesign.tight,
    Color? color,
  }) => typeStyle(size, color ?? _white, weight: weight, kerning: kerning);

  void _text(
    Canvas canvas,
    String text,
    TextStyle style,
    double x,
    double cy, {
    double anchor = 0,
  }) {
    final p = textPainter(text, style);
    p.paint(canvas, Offset(x - anchor * p.width, cy - p.height / 2));
  }

  void _face(
    Canvas canvas,
    int person,
    double cx,
    double cy,
    double radius,
    double alpha, {
    double sx = 1,
    double sy = 1,
    bool zoom = false,
  }) {
    final images = this.images;
    if (images == null || alpha <= .001) return;
    final image = images[person];
    final size = radius * 2 * (zoom ? AuraDesign.faceZoom : 1);
    final top = -size / 2 + (zoom ? size * AuraDesign.faceLift : 0);
    canvas
      ..save()
      ..translate(cx, cy)
      ..scale(sx, sy)
      ..clipRRect(
        RRect.fromRectXY(
          Rect.fromCircle(center: Offset.zero, radius: radius),
          radius,
          radius,
        ),
      );
    _image.color = Color.fromRGBO(255, 255, 255, auraClamp(alpha));
    canvas
      ..drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(-size / 2, top, size, size),
        _image,
      )
      ..restore();
  }

  void _content(Canvas canvas, double u) {
    final m = machine, d = m.drive, ms = look.ms;
    // Owner, route and account.
    final identity = m.reduced ? (m.route ? 1.0 : 0.0) : d.identity.value;
    if (d.chosen >= 0)
      _face(canvas, d.chosen + 1, 40 + 14 * identity, 37, 11, d.identity.value);
    _face(canvas, 0, 40, 37, 11, 1);
    final name = m.route && d.chosen >= 0
        ? 'Ana › ${AuraWords.names[d.chosen]}'
        : AuraWords.owner;
    _text(
      canvas,
      name,
      _style(12, kerning: 0, color: rgb(0xFFFFFF, .85)),
      56 + 14 * identity,
      37,
    );
    _fill.color = const Color.fromRGBO(38, 6, 112, .42);
    canvas.drawCircle(const Offset(326, 37), 11, _fill);
    AuraIcons.draw(
      canvas,
      AuraIcons.info,
      315,
      26,
      22,
      1.5,
      rgb(0xFFFFFF, .72),
    );
    _chip(canvas, u);
    // The balance, rolling with the finger.
    final balanceStyle = _style(34, weight: FontWeight.w600, kerning: -.6);
    final bw = look.balance.width(balanceStyle);
    look.balance.paint(canvas, balanceStyle, 181 - bw / 2, 98, ms);
    // The pane.
    _text(canvas, AuraWords.last, _style(11, color: _sub), 26, 219);
    _text(
      canvas,
      AuraWords.all,
      _style(11, color: rgb(0xFFFFFF, .9)).copyWith(
        decoration: TextDecoration.underline,
        decorationColor: rgb(0xFFFFFF, .9),
      ),
      336,
      219,
      anchor: 1,
    );
    _receipts(canvas, u);
    for (var i = 0; i < 5; i++) {
      _friend(canvas, i);
    }
    for (var i = 0; i < 4; i++) {
      _pillow(canvas, i, u);
    }
  }

  void _chip(Canvas canvas, double u) {
    final m = machine, blend = m.drive.chip.value;
    final style = _style(10, weight: FontWeight.w500, kerning: .2);
    final before = math.max(
      90.0,
      textPainter(AuraWords.balance, style).width + 20,
    );
    final after = math.max(
      90.0,
      textPainter(AuraWords.after, style).width + 20,
    );
    final width = m.reduced
        ? (blend < .5 ? before : after)
        : before + (after - before) * blend;
    final chip = RRect.fromRectXY(
      Rect.fromCenter(center: const Offset(181, 58), width: width, height: 22),
      11,
      11,
    );
    final alpha = m.reduced ? (2 * blend - 1).abs() : 1.0;
    _fill.color = rgb(0xFFFFFF, .16 * alpha);
    canvas.drawRRect(chip, _fill);
    _line
      ..color = rgb(0xFFFFFF, .18 * alpha)
      ..strokeWidth = 1;
    canvas.drawRRect(chip.deflate(.5), _line);
    final blur = m.reduced ? 0.0 : 8 * blend * (1 - blend);
    _chipLabel(canvas, AuraWords.balance, style, 1 - blend, blur);
    _chipLabel(canvas, AuraWords.after, style, blend, blur);
  }

  void _chipLabel(
    Canvas canvas,
    String text,
    TextStyle style,
    double a,
    double blur,
  ) {
    if (a <= .001) return;
    final p = textPainter(text, style);
    final at = Offset(181 - p.width / 2, 58 - p.height / 2);
    if (blur <= .01 && a >= .999) return p.paint(canvas, at);
    _layer
      ..color = Color.fromRGBO(255, 255, 255, a)
      ..imageFilter = blur > .01
          ? ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur)
          : null;
    canvas.saveLayer(
      Rect.fromLTWH(at.dx - 12, at.dy - 12, p.width + 24, p.height + 24),
      _layer,
    );
    p.paint(canvas, at);
    canvas.restore();
    _layer.imageFilter = null;
  }

  void _receipts(Canvas canvas, double u) {
    final m = machine, d = m.drive;
    final previous = m.previous;
    final writing = previous != null;
    final radius = math.max(
      0.0,
      d.receiptClock.value * AuraFlow.rippleSpeed / 1000,
    );
    final fade = auraClamp(d.receiptClock.value / AuraFlow.receiptFade);
    final circle = Rect.fromCircle(
      center: Offset(d.receiptX, auraLandY),
      radius: radius,
    );
    if (previous != null) {
      canvas.save();
      if (!m.reduced) {
        _clip
          ..reset()
          ..fillType = PathFillType.evenOdd
          ..addRect(const Rect.fromLTWH(-50, -50, 462, 462))
          ..addOval(circle);
        canvas.clipPath(_clip);
      }
      _receipt(canvas, previous, m.reduced ? 1 - fade : 1, u);
      canvas.restore();
    }
    canvas.save();
    if (writing && !m.reduced) {
      _clip
        ..reset()
        ..fillType = PathFillType.nonZero
        ..addOval(circle);
      canvas.clipPath(_clip);
    }
    _receipt(canvas, m.receipt, m.reduced && writing ? fade : 1, u);
    canvas.restore();
  }

  void _receipt(Canvas canvas, AuraReceipt r, double alpha, double u) {
    if (alpha <= .001) return;
    paintGroup(canvas, const Rect.fromLTWH(20, 228, 322, 48), alpha, () {
      if (r.friend >= 0) {
        _face(canvas, r.friend + 1, 46, 252, 18, 1);
      } else {
        if (_pearlU != u || _pearl == null) {
          _pearlU = u;
          _pearl = ui.Gradient.linear(
            const Offset(28, 234),
            const Offset(28 + 28.8, 270),
            [_white, rgb(0xCFC1E4)],
          );
        }
        _fill
          ..color = _white
          ..shader = _pearl;
        canvas.drawCircle(const Offset(46, 252), 18, _fill);
        _fill.shader = null;
        AuraIcons.draw(
          canvas,
          AuraIcons.orbit,
          34,
          240,
          24,
          1.5,
          rgb(0x8A4FD8),
        );
      }
      _text(
        canvas,
        r.friend < 0 ? AuraWords.title : AuraWords.names[r.friend],
        _style(14, weight: FontWeight.w600),
        72,
        245,
      );
      _text(
        canvas,
        r.friend < 0 ? AuraWords.date : AuraWords.now,
        _style(11, color: _sub),
        72,
        262,
      );
      _text(
        canvas,
        '${r.friend < 0 ? '' : '−'}\$${auraCents(r.cents)}',
        typeStyle(
          16,
          _white,
          weight: FontWeight.w600,
          kerning: AuraDesign.tight,
          tabular: true,
        ),
        334,
        259,
        anchor: 1,
      );
    });
  }

  void _friend(Canvas canvas, int index) {
    final m = machine, d = m.drive;
    auraLipPose(
      _pose,
      index,
      d.chosen,
      d.formed.value,
      d.leaving,
      d.unformed.value,
    );
    final at = index * 4;
    var x = _pose.dx + d.offsets[at].value;
    var y =
        _pose.dy + d.offsets[at + 1].value + auraNudgeDip(index, d.nudge.value);
    var sx = _pose.scale + d.offsets[at + 2].value;
    var sy = sx;
    var opacity = _pose.opacity + d.offsets[at + 3].value;
    if (index == d.chosen) {
      x += d.pullX.value;
      y += d.pullY.value;
      if (d.phase == AuraPhase.sending) {
        final drop = _send.of(d.clock.value, d.fromY);
        final bud = d.clock.value > _moments.of(d.fromY).bud;
        x = bud ? 0 : d.fromX - auraSlotX(index);
        y = bud ? 0 : drop.y - AuraDesign.lipCy;
        sx = bud ? drop.bud : drop.wide;
        sy = bud ? drop.bud : drop.tall;
        opacity = bud ? drop.budOpacity : drop.presence;
        if (m.reduced)
          opacity = bud
              ? drop.budOpacity
              : math.max(0, 1 - d.clock.value / AuraFlow.departureFade);
      }
    }
    final compression = d.phase == AuraPhase.sending && index == d.chosen
        ? 1.0
        : 1 - .04 * d.friendPress[index].value;
    if (!m.reduced && d.entered.value >= 0) {
      final growth = auraEnterScale(index, d.entered.value);
      sx *= growth;
      sy *= growth;
      opacity *= auraEnterOpacity(index, d.entered.value);
    }
    if (m.reduced) {
      x = 0;
      y = 0;
      sx = sy = 1;
    }
    if (sx <= 0 || sy <= 0) return;
    _face(
      canvas,
      index + 1,
      auraSlotX(index) + x,
      AuraDesign.lipCy + y,
      18,
      opacity,
      sx: sx * compression,
      sy: sy * compression,
      zoom: true,
    );
  }

  void _pillow(Canvas canvas, int index, double u) {
    final m = machine, d = m.drive, ms = look.ms;
    final trade = m.reduced ? (d.wide.value < .5 ? 0.0 : 1.0) : d.wide.value;
    final fr = _frames.of(trade);
    final labelled = index >= 2;
    final style = _style(15, weight: FontWeight.w500);
    final label = labelled
        ? textPainter(AuraWords.actions[index], style)
        : null;
    final labelWidth = label?.width ?? 0.0;
    final priced =
        index == 3 && d.phase != AuraPhase.rest && !m.landed && d.amount > 0;
    final amountWidth = priced ? look.amount.width(style) : 0.0;
    final space = priced ? textPainter(' ', style).width : 0.0;
    final icon = labelled ? 14.0 : 18.0;
    final gap = labelled ? 5.0 : 0.0;
    final rowWidth =
        labelWidth + gap + icon + (priced ? amountWidth + space : 0);
    final cx = fr.xs[index] + fr.widths[index] / 2 + (labelled ? 1 : 0);
    const cy = 324.0;
    final compression = m.reduced ? 1.0 : 1 - .04 * d.press[index].value;
    final alpha = m.reduced && labelled
        ? (1 - 2 * auraClamp(d.wide.value)).abs()
        : 1.0;
    paintGroup(
      canvas,
      Rect.fromCenter(center: Offset(cx, cy), width: rowWidth + 40, height: 40),
      alpha,
      () {
        canvas
          ..save()
          ..translate(cx, cy)
          ..scale(compression)
          ..translate(-rowWidth / 2, -10);
        if (label != null) {
          final a = index == 2 ? math.max(0.0, 1 - d.wide.value * 2) : 1.0;
          paintGroup(canvas, Rect.fromLTWH(-4, -4, labelWidth + 8, 28), a, () {
            label.paint(canvas, Offset(0, 10 - label.height / 2));
          });
        }
        if (priced)
          look.amount.paint(canvas, style, labelWidth + space, 10, ms);
        final ax = rowWidth - icon, ay = (20 - icon) / 2;
        final path = AuraIcons.actions[index];
        if (index == 2) {
          AuraIcons.draw(
            canvas,
            path,
            ax - (labelWidth + 5) / 2 * trade,
            ay,
            icon,
            1.5,
            _white,
          );
        } else if (index == 3) {
          final sending = d.phase == AuraPhase.sending;
          final out = sending
              ? math.min(1.0, d.clock.value / AuraFlow.arrowExitTime)
              : 0.0;
          final enter = sending
              ? auraClamp(
                  (d.clock.value - AuraFlow.arrowEnterDelay) /
                      AuraFlow.arrowEnterTime,
                )
              : 0.0;
          if (out < 1) {
            AuraIcons.draw(
              canvas,
              path,
              ax,
              ay - (m.reduced ? 0 : 12 * out),
              icon,
              1.5,
              rgb(0xFFFFFF, 1 - out),
            );
          }
          if (enter > 0) {
            AuraIcons.draw(
              canvas,
              path,
              ax,
              ay + (m.reduced ? 0 : 8 * (1 - enter)),
              icon,
              1.5,
              rgb(0xFFFFFF, enter),
            );
          }
        } else {
          AuraIcons.draw(canvas, path, ax, ay, icon, 1.5, _white);
        }
        canvas.restore();
      },
    );
  }

  void _hint(Canvas canvas, double shown) {
    final l = layout;
    if (shown <= .001) return;
    final size = AuraDesign.hintSize * look.textScale;
    final style = typeStyle(
      size,
      rgb(0xFFFFFF, .6),
      lineHeight: AuraDesign.hintLine * look.textScale,
    );
    final top = l.y + l.width + AuraDesign.hintGap;
    final fade = look.hintFade(look.ms);
    void line(String text, double a) {
      if (a <= .001 || text.isEmpty) return;
      final p = textPainter(
        text,
        style,
        width: l.width,
        align: TextAlign.center,
        maxLines: 2,
      );
      paintGroup(
        canvas,
        Rect.fromLTWH(l.x - 4, top - 4, l.width + 8, p.height + 8),
        a,
        () {
          p.paint(canvas, Offset(l.x, top));
        },
      );
    }

    line(look.hintBefore, shown * (1 - fade));
    line(look.hint, shown * fade);
  }

  @override
  bool shouldRepaint(AuraCardPainter old) =>
      old.layout.card != layout.card ||
      old.shell != shell ||
      old.uniforms != uniforms ||
      old.images != images;
}
