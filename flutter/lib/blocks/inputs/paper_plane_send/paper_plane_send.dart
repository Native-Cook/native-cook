import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/mesh3d.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = PaperPlaneSendMotion;

abstract final class _K {
  static const asset = 'lib/blocks/inputs/paper_plane_send/assets/plane.glb';
  static const gutter = 16.0;
  static const fieldH = 40.0,
      fieldR = 20.0,
      send = 36.0,
      sendGap = 8.0,
      rowBottom = 10.0;
  static const textX = 14.0, textLine = 21.0;
  static const threadGap = 16.0,
      sheetGap = 44.0,
      sheetPtMax = 200.0,
      paperR = 1.5,
      dot = 44.0;
  static const bubbleH = 38.0, bubbleGap = 6.0, receiptH = 20.0;
  static const shift = bubbleH + bubbleGap + receiptH;
  static const pullMax = 84.0,
      throwPt = 28.0,
      throwV = 500.0,
      throwVFull = 3000.0;

  /// The pull's spring back: `interpolatingSpring(mass: 1, stiffness: 260, damping: 15)`.
  static const pullK = 260.0;
  static final pullZeta = 15 / (2 * math.sqrt(260));
  static final pullSettle = springSettleTime(
    stiffness: pullK,
    damping: pullZeta,
    epsilon: .002,
  );

  /// Seconds after the field is left empty before the film plays again.
  static const resume = 2.0;
}

/// Where things are on this screen (Swift's `Layout`).
class _Layout {
  _Layout(Size size, EdgeInsets pad, double sentTextW) {
    W = size.width;
    H = size.height;
    top = pad.top;
    fieldY = H - pad.bottom - _K.rowBottom - _K.fieldH;
    fieldW = W - _K.gutter * 2 - _K.send - _K.sendGap;
    sendX = W - _K.gutter - _K.send;
    sendY = fieldY + (_K.fieldH - _K.send) / 2;
    sheetPt = math.min(_K.sheetPtMax, W * .5);
    sheetH = sheetPt * _M.sheetW / _M.sheetL;
    sheetCx = W / 2;
    sheetCy = fieldY - _K.sheetGap - sheetH / 2;
    threadBottom = fieldY - _K.threadGap;
    col = W - _K.gutter * 2;
    slotW = math.min(col * .82, sentTextW.ceilToDouble() + 28);
    geo = PlaneGeo(
      w: W,
      h: H,
      sheetX: W / 2,
      sheetY: sheetCy,
      slotX: W - _K.gutter - slotW / 2,
      slotY: threadBottom - _K.receiptH - _K.bubbleH / 2,
      sheetPt: sheetPt,
    );
  }

  late final double W,
      H,
      top,
      fieldY,
      fieldW,
      sendX,
      sendY,
      sheetPt,
      sheetH,
      sheetCx,
      sheetCy;
  late final double threadBottom, col, slotW;
  late final PlaneGeo geo;
}

/// A chat composer whose message leaves as a real sheet of paper: the text types itself, send is pressed,
/// the message rises out of the field as flat paper, a 3D sheet (plane.glb, sixteen hinged panels) takes
/// over the same rectangle and folds itself into a dart along its creases, flies a banked arc over the
/// thread and lands as the new bubble, which pops in on a spring; "Delivered" follows.
///
/// Touch: tap send, or drag it up and let go to throw (a harder flick flies a bigger arc). The field is a
/// real text field: tap it to write your own message. Reduce Motion: the still with the message delivered.
class PaperPlaneSend extends StatefulWidget {
  const PaperPlaneSend({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onSend,
  });

  /// Types and sends the message by itself in a loop, without the keyboard.
  final bool autoPlay;

  /// Freezes the film at this time (seconds, modulo [PaperPlaneSendMotion.loop]).
  final double? previewTime;
  final ValueChanged<String>? onSend;

  /// Loads the model (tests await this inside `runAsync`).
  static Future<void> loadResources() => Mesh3D.load(_K.asset);

  @override
  State<PaperPlaneSend> createState() => PaperPlaneSendState();
}

class PaperPlaneSendState extends State<PaperPlaneSend>
    with SingleTickerProviderStateMixin, EngineClock {
  final field = TextEditingController();
  final focus = FocusNode();
  final frame = ValueNotifier(0);
  MeshScene? scene;

  // the film's clock (Swift's PaperPlaneSendController)
  double? _start;
  bool running = false;
  double amp = 1;
  int sends = 0;
  double _t = 0;
  double? _resumeAt;
  bool _started = false, _applying = false;

  /// The message on its way (the script's, or what was typed).
  String sent = _M.message;

  // the send button: press (eased) and pull (finger, then a spring)
  double _pressFrom = 0, _pressTo = 0, _pressAt = -10, _pressDur = .09;
  bool _down = false, _dragging = false;
  double _pull = 0, _pullFrom = 0, _pullV = 0, _pullAt = -10;
  Offset _downAt = Offset.zero;
  VelocityTracker? _velocity;

  _Layout? _layout;
  Size? _layoutSize;
  EdgeInsets? _layoutPad;
  String? _layoutSent;

  bool get previewing => widget.previewTime != null;

  /// The film plays by itself: autoplay, motion allowed, nobody writing.
  bool get film => widget.autoPlay && !reducedMotion && !editing;
  bool get editing => focus.hasFocus || (!_applying && _userText);
  bool _userText = false;

  /// The film's time drawn this frame.
  double get t {
    final p = widget.previewTime;
    if (p != null) return p % _M.loop;
    if (reducedMotion) return _M.reducedT;
    return _t;
  }

  double get pressed {
    final k = clamp01((now - _pressAt) / _pressDur);
    return _pressFrom + (_pressTo - _pressFrom) * Curves.easeOut.transform(k);
  }

  double get pull {
    if (_dragging) return _pull;
    final dt = now - _pullAt;
    if (dt >= _K.pullSettle) return 0;
    return spring(
      _pullFrom,
      0,
      dt,
      velocity: _pullV,
      stiffness: _K.pullK,
      damping: _K.pullZeta,
    );
  }

  _Layout layoutFor(Size size, EdgeInsets pad) {
    if (_layout == null ||
        size != _layoutSize ||
        pad != _layoutPad ||
        sent != _layoutSent) {
      _layoutSize = size;
      _layoutPad = pad;
      _layoutSent = sent;
      final w = textPainter(
        sent,
        typeStyle(16, rgb(_M.ink)),
        maxLines: 1,
      ).width;
      _layout = _Layout(size, pad, w)..geo.amp = amp;
    }
    return _layout!..geo.amp = amp;
  }

  @override
  void initState() {
    super.initState();
    final cached = Mesh3D.cached(_K.asset);
    if (cached != null) {
      scene = MeshScene(cached);
    } else {
      Mesh3D.load(_K.asset).then((mesh) {
        if (!mounted) return;
        scene = MeshScene(mesh);
        frame.value++;
      });
    }
    focus.addListener(_focusChanged);
    field.addListener(_textChanged);
  }

  @override
  void dispose() {
    focus.dispose();
    field.dispose();
    frame.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      running = widget.autoPlay && !reducedMotion && !previewing;
      _syncField();
      wake();
    }
  }

  @override
  void didUpdateWidget(PaperPlaneSend old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay &&
        widget.autoPlay &&
        !running &&
        !editing) {
      running = true;
      _start = null;
    }
    _syncField();
    frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    if (!_started) return;
    running = !reduced && widget.autoPlay && !editing;
    _start = null;
    _t = 0;
    _syncField();
    frame.value++;
  }

  /// While the film plays, the field holds the script's typed part (set, never focused).
  void _syncField() {
    if (editing) return;
    final n = _M.typedCount(t);
    final text = n == 0 ? '' : _M.message.substring(0, n);
    if (field.text == text) return;
    _applying = true;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _applying = false;
  }

  void _setField(String text) {
    _applying = true;
    field.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _applying = false;
  }

  void _textChanged() {
    if (_applying) return;
    _userText = field.text.isNotEmpty;
    frame.value++;
  }

  void _focusChanged() {
    if (focus.hasFocus) {
      // a touch on the field ends the script's typing: the field is the person's now
      _resumeAt = null;
      if (running && _t < _M.lift) {
        running = false;
        _start = null;
        _t = 0;
        _setField('');
      }
    } else if (field.text.isEmpty) {
      _userText = false;
      if (!running && widget.autoPlay && !reducedMotion)
        _resumeAt = now + _K.resume;
    }
    frame.value++;
    wake();
  }

  /// A finger sends: the clock jumps to the moment the message leaves the field. [throwAmp] is the
  /// throw's size.
  void send({double throwAmp = 1}) {
    if (reducedMotion || previewing) return;
    // already on its way (or the receipt is still up): let it finish
    if (running && _t >= _M.lift && _t < _M.resetEnd) return;
    final typed = editing ? field.text.trim() : '';
    sent = typed.isEmpty ? _M.message : typed;
    amp = throwAmp;
    _start = now - _M.lift;
    _t = _M.lift;
    running = true;
    _resumeAt = null;
    sends++;
    _userText = false;
    _setField('');
    if (focus.hasFocus) focus.unfocus();
    HapticFeedback.lightImpact();
    widget.onSend?.call(sent);
    frame.value++;
    wake();
  }

  @override
  bool get moving =>
      !previewing &&
      (running ||
          _resumeAt != null ||
          _dragging ||
          now - _pullAt < _K.pullSettle ||
          now - _pressAt < _pressDur);

  @override
  void onTick(double now, double dt) {
    final prev = _t;
    if (running) {
      _start ??= now;
      var el = math.max(0.0, now - _start!);
      if (el >= _M.loop) {
        // the loop's seam: a throw's bigger arc is over; without the film it stops here
        _start = _start! + _M.loop * (el / _M.loop).floorToDouble();
        el = now - _start!;
        amp = 1;
        sent = _M.message;
        if (!film) {
          running = false;
          _start = null;
          el = 0;
        }
      }
      _t = el;
    } else {
      _t = 0;
    }
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (!editing && widget.autoPlay && !reducedMotion && !running) {
        running = true;
        _start = now;
        _t = 0;
      }
    }
    if (running && !reducedMotion) {
      // the film's finger presses send; the message lands
      if (prev < _M.tap && _t >= _M.tap && _t < _M.lift)
        HapticFeedback.lightImpact();
      if (prev < _M.pop && _t >= _M.pop) HapticFeedback.lightImpact();
    }
    _syncField();
    frame.value++;
  }

  // MARK: the send button's touch (tap sends; drag up and let go to throw)

  void _press(bool on) {
    final from = pressed;
    _pressFrom = from;
    _pressTo = on ? 1 : 0;
    _pressAt = now;
    _pressDur = on ? .09 : .16;
  }

  void _onDown(PointerDownEvent e) {
    if (previewing) return;
    _down = true;
    _dragging = false;
    _downAt = e.position;
    _pull = 0;
    _velocity = VelocityTracker.withKind(e.kind)
      ..addPosition(e.timeStamp, e.position);
    _press(true);
    frame.value++;
    wake();
  }

  void _onMove(PointerMoveEvent e) {
    if (!_down) return;
    _velocity?.addPosition(e.timeStamp, e.position);
    final d = e.position - _downAt;
    if (d.dy.abs() >= 8 || d.dx.abs() >= 8 || _dragging) _dragging = true;
    if (d.dy.abs() >= 8 || _pull != 0) {
      final up = d.dy < 0 ? -d.dy : 0.0;
      _pull = -_K.pullMax * (1 - 1 / (up / _K.pullMax + 1));
    }
    frame.value++;
    wake();
  }

  void _onUp(PointerUpEvent e) {
    if (!_down) return;
    _down = false;
    _velocity?.addPosition(e.timeStamp, e.position);
    final d = e.position - _downAt;
    final vy = _velocity?.getVelocity().pixelsPerSecond.dy ?? 0;
    final dragged =
        _dragging || _pull != 0 || d.dy.abs() >= 8 || d.dx.abs() >= 8;
    _press(false);
    if (!dragged) {
      send();
    } else if (d.dy < -_K.throwPt || vy < -_K.throwV) {
      final k = clamp01((-vy - _K.throwV) / (_K.throwVFull - _K.throwV));
      send(throwAmp: 1 + (_M.throwMax - 1) * k);
    }
    _pullFrom = _pull;
    _pullV = _pull == 0 ? 0 : vy;
    _pullAt = now;
    _dragging = false;
    _pull = 0;
    frame.value++;
    wake();
  }

  void _onCancel(PointerCancelEvent e) {
    _down = false;
    _press(false);
    _pullFrom = _pull;
    _pullV = 0;
    _pullAt = now;
    _dragging = false;
    _pull = 0;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Semantics(
      container: true,
      label: 'Paper plane send',
      hint:
          'A chat composer: the message folds into a paper plane and flies into the thread',
      child: ColoredBox(
        color: rgb(_M.bg),
        child: LayoutBuilder(
          builder: (context, box) {
            final l = layoutFor(box.biggest, pad);
            final textStyle = typeStyle(16, rgb(_M.ink));
            return Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _BackPainter(this, l)),
                  ),
                ),
                // the field: a real text field the film types into without focusing it
                Positioned(
                  left: _K.gutter,
                  top: l.fieldY,
                  width: l.fieldW,
                  height: _K.fieldH,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: focus.requestFocus,
                    child: Padding(
                      padding: const EdgeInsets.only(left: _K.textX, right: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Semantics(
                          label: 'Message',
                          textField: true,
                          child: EditableText(
                            controller: field,
                            focusNode: focus,
                            maxLines: 1,
                            style: textStyle,
                            strutStyle: StrutStyle.fromTextStyle(
                              textStyle.copyWith(height: _K.textLine / 16),
                            ),
                            cursorColor: rgb(_M.bubbleOut),
                            backgroundCursorColor: rgb(_M.mute),
                            textInputAction: TextInputAction.send,
                            onTapOutside: (_) => focus.unfocus(),
                            onSubmitted: (_) => send(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _FrontPainter(this, l)),
                  ),
                ),
                Positioned(
                  left: l.sendX - 10,
                  top: l.sendY - 10,
                  width: _K.send + 20,
                  height: _K.send + 20,
                  child: Semantics(
                    button: true,
                    label: 'Send',
                    hint:
                        'Sends the message as a paper plane; drag up to throw it',
                    onTap: send,
                    child: Listener(
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _onDown,
                      onPointerMove: _onMove,
                      onPointerUp: _onUp,
                      onPointerCancel: _onCancel,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

// MARK: painting

final _fill = Paint();
final _stroke = Paint()..style = PaintingStyle.stroke;

void _rrect(Canvas canvas, RRect r, Color color) =>
    canvas.drawRRect(r, _fill..color = color);

/// Background, header, thread and composer: everything under the field's text.
class _BackPainter extends CustomPainter {
  _BackPainter(this.s, this.l) : super(repaint: s.frame);
  final PaperPlaneSendState s;
  final _Layout l;

  static ui.Gradient? _bg;
  static double _bgH = 0;
  static final _avatar = ui.Gradient.linear(
    Offset.zero,
    const Offset(36, 36),
    [rgb(0xF2B36B), rgb(0xE0764A), rgb(0xB9483C)],
    const [0, .5, 1],
  );

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.t;
    if (_bg == null || _bgH != l.H) {
      _bgH = l.H;
      _bg = ui.Gradient.linear(Offset.zero, Offset(0, l.H), [
        rgb(_M.bgTop),
        rgb(_M.bg),
      ]);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = _bg);
    _header(canvas);
    _thread(canvas, t);
    _composer(canvas, t);
  }

  void _header(Canvas canvas) {
    final y = l.top + 6;
    canvas
      ..save()
      ..translate(_K.gutter, y + 4)
      ..drawCircle(const Offset(18, 18), 18, Paint()..shader = _avatar)
      ..restore();
    final ini = textPainter(
      _M.contactInitials,
      typeStyle(14, rgb(0xFFF7EE), weight: FontWeight.w700),
    );
    ini.paint(
      canvas,
      Offset(_K.gutter + 18 - ini.width / 2, y + 22 - ini.height / 2),
    );
    final name = textPainter(
      _M.contact,
      typeStyle(16, rgb(_M.ink), weight: FontWeight.w600),
    );
    final x = _K.gutter + 36 + 10;
    name.paint(canvas, Offset(x, y + 3.5 + 10 - name.height / 2));
    final active = textPainter('Active now', typeStyle(13, rgb(_M.mute)));
    active.paint(canvas, Offset(x, y + 23.5 + 8.5 - active.height / 2));
    final app = textPainter(
      _M.app,
      typeStyle(13, rgb(_M.ink, .8), weight: FontWeight.w600),
    );
    app.paint(
      canvas,
      Offset(l.W - _K.gutter - app.width, y + 22 - app.height / 2),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, l.top + 56, l.W, 1 / 3),
      _fill..color = rgb(0xFFFFFF, .08),
    );
  }

  static RRect bubbleShape(Rect r, bool out) => RRect.fromRectAndCorners(
    r,
    topLeft: const Radius.circular(19),
    topRight: const Radius.circular(19),
    bottomLeft: Radius.circular(out ? 19 : 6),
    bottomRight: Radius.circular(out ? 6 : 19),
  );

  /// One bubble with its left/right edge at [x] ([out] = right-aligned).
  static void bubble(
    Canvas canvas,
    String text,
    bool out,
    double edge,
    double y,
    double maxW,
  ) {
    final p = textPainter(text, typeStyle(16, rgb(_M.ink)), maxLines: 1);
    final w = math.min(maxW, p.width.ceilToDouble() + 28);
    final r = Rect.fromLTWH(out ? edge - w : edge, y, w, _K.bubbleH);
    final shape = bubbleShape(r, out);
    _rrect(canvas, shape, rgb(out ? _M.bubbleOut : _M.bubbleIn));
    if (!out) {
      canvas.drawRRect(
        shape.deflate(1 / 6),
        _stroke
          ..strokeWidth = 1 / 3
          ..color = rgb(0xFFFFFF, .06),
      );
    }
    p.paint(canvas, Offset(r.left + 14, y + (_K.bubbleH - p.height) / 2));
  }

  void _thread(Canvas canvas, double t) {
    final olderH = _K.bubbleH * 3 + _K.bubbleGap * 2;
    final top = l.threadBottom - olderH - _K.shift * _M.shiftAt(t);
    for (var i = 0; i < _M.thread.length; i++) {
      final (out, text) = _M.thread[i];
      bubble(
        canvas,
        text,
        out,
        out ? _K.gutter + l.col : _K.gutter,
        top + i * (_K.bubbleH + _K.bubbleGap),
        l.col * .82,
      );
    }
    final o = _M.bubbleOpacity(t);
    final y = l.threadBottom - _K.receiptH - _K.bubbleH;
    final right = _K.gutter + l.col;
    paintGroup(
      canvas,
      Rect.fromLTWH(right - l.col, y - 40, l.col, _K.bubbleH + 40),
      o,
      () {
        paintAbout(
          canvas,
          Offset(right, y + _K.bubbleH),
          () => bubble(canvas, s.sent, true, right, y, l.col * .82),
          scale: _M.bubbleScale(t),
        );
      },
    );
    final d = _M.deliveredAt(t);
    if (d > .001) {
      final p = textPainter(
        _M.delivered,
        typeStyle(12, rgb(_M.mute, d), weight: FontWeight.w500),
      );
      p.paint(
        canvas,
        Offset(
          _K.gutter + l.col - 4 - p.width,
          l.threadBottom - _K.receiptH / 2 - p.height / 2,
        ),
      );
    }
  }

  void _composer(Canvas canvas, double t) {
    final f = RRect.fromRectAndRadius(
      Rect.fromLTWH(_K.gutter, l.fieldY, l.fieldW, _K.fieldH),
      const Radius.circular(_K.fieldR),
    );
    _rrect(canvas, f, rgb(_M.field));
    canvas.drawRRect(
      f.deflate(1 / 6),
      _stroke
        ..strokeWidth = 1 / 3
        ..color = rgb(0xFFFFFF, .12),
    );
    if (s.field.text.isEmpty) {
      final p = textPainter('Message', typeStyle(16, rgb(_M.mute)));
      p.paint(
        canvas,
        Offset(_K.gutter + _K.textX, l.fieldY + (_K.fieldH - p.height) / 2),
      );
    }

    // the send button
    final lit = s.editing
        ? (s.field.text.trim().isEmpty ? 0.0 : 1.0)
        : _M.sendLitAt(t);
    final ghost = _M.ghostPressed(t);
    final c = Offset(l.sendX + _K.send / 2, l.sendY + _K.send / 2 + s.pull);
    const r = _K.send / 2;
    paintAbout(canvas, c, () {
      canvas
        ..drawCircle(
          c.translate(0, 3),
          r,
          _fill
            ..color = rgb(0x000000, .35)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
        )
        ..drawCircle(
          c,
          r,
          _fill
            ..maskFilter = null
            ..color = rgb(0x363B46),
        );
      if (lit > .001) {
        canvas
          ..drawCircle(c, r, _fill..color = rgb(_M.bubbleOut, lit))
          ..drawCircle(
            c,
            r - 1 / 6,
            _stroke
              ..strokeWidth = 1 / 3
              ..color = rgb(0xFFFFFF, .28 * lit),
          );
      }
      // SF Symbol arrow.up, bold 17
      final arrow = Path()
        ..moveTo(c.dx, c.dy + 7)
        ..lineTo(c.dx, c.dy - 6.6)
        ..moveTo(c.dx - 6.2, c.dy - .6)
        ..lineTo(c.dx, c.dy - 6.8)
        ..lineTo(c.dx + 6.2, c.dy - .6);
      canvas.drawPath(
        arrow,
        _stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF),
      );
      _stroke
        ..strokeCap = StrokeCap.butt
        ..strokeJoin = StrokeJoin.miter;
    }, scale: 1 - .1 * math.max(ghost, s.pressed));
  }

  @override
  bool shouldRepaint(_BackPainter old) => old.l != l;
}

/// Over the field: the paper's shadow, the 2D paper, the 3D plane and the film's finger.
class _FrontPainter extends CustomPainter {
  _FrontPainter(this.s, this.l) : super(repaint: s.frame);
  final PaperPlaneSendState s;
  final _Layout l;

  static final _shadow = List<double>.filled(5, 0);
  static final _pose = PlanePose();
  static final _shadowShader = ui.Gradient.radial(
    Offset.zero,
    1,
    [rgb(0, .95), rgb(0, .6), rgb(0, .18), rgb(0, 0)],
    const [0, .45, .78, 1],
  );
  static final _root = Matrix4.identity();
  static final _hingeM = List.generate(
    _M.hinges.length,
    (_) => Matrix4.identity(),
  );
  static final _camera = MeshCamera(
    fovYDegrees: _M.vfovDeg,
    near: _M.near,
    far: _M.far,
  );

  /// The IBL (a bright loft) as a hemisphere, a warm key (5600 K) and a cool fill (7500 K), measured
  /// against the Swift recording's flat sheet.
  static final lighting = MeshLighting(
    keyDirX: .42,
    keyDirY: -.5,
    keyDirZ: -.76,
    keyColor: rgb(0xFFEEE3),
    keyIntensity: .6,
    fillDirX: -.6,
    fillDirY: .35,
    fillDirZ: -.72,
    fillColor: rgb(0xE6EBFF),
    fillIntensity: .1,
    skyColor: rgb(0xEDE6D8),
    groundColor: rgb(0x8E8A84),
    ambientIntensity: .5,
    rimColor: rgb(0xFFFFFF),
    rimIntensity: .08,
    specularIntensity: .08,
  );

  static MeshScene? _foldedScene;
  static double _foldedAt = -1;

  @override
  void paint(Canvas canvas, Size size) {
    final t = s.t;
    final g = l.geo;
    _shadowLayer(canvas, t, g);
    _paper(canvas, t);
    _plane(canvas, t, g);
    _ghost(canvas, t);
  }

  void _shadowLayer(Canvas canvas, double t, PlaneGeo g) {
    _M.shadowAt(t, g, _shadow);
    final a = _shadow[4];
    if (a <= .002) return;
    canvas
      ..save()
      ..translate(_shadow[0], _shadow[1])
      ..scale(_shadow[2], _shadow[3])
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = _shadowShader
          ..color = rgb(0, a),
      )
      ..restore();
  }

  void _paper(Canvas canvas, double t) {
    final alpha = _M.paperAlpha(t);
    if (alpha <= .001) return;
    final k = _M.liftAt(t);
    final w = l.fieldW + (l.sheetPt - l.fieldW) * k;
    final h = _K.fieldH + (l.sheetH - _K.fieldH) * k;
    final cx =
        _K.gutter + l.fieldW / 2 + (l.sheetCx - _K.gutter - l.fieldW / 2) * k;
    final cy =
        l.fieldY + _K.fieldH / 2 + (l.sheetCy - l.fieldY - _K.fieldH / 2) * k;
    final r = Rect.fromLTWH(cx - w / 2, cy - h / 2, w, h);
    final shape = RRect.fromRectAndRadius(
      r,
      Radius.circular(_K.fieldR + (_K.paperR - _K.fieldR) * k),
    );
    paintGroup(canvas, r.inflate(40).translate(4, 12), alpha, () {
      canvas
        ..drawRRect(
          shape.shift(const Offset(4, 12)),
          _fill
            ..color = rgb(0, .1 + .3 * k)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, (4 + 14 * k) / 2),
        )
        ..drawRRect(
          shape,
          _fill
            ..maskFilter = null
            ..color = rgb(_M.paper),
        );
      final words = _M.wordsAlpha(t);
      if (words > .001) {
        final box = math.max(0.0, w - _K.textX);
        final p = textPainter(
          s.sent,
          typeStyle(16, rgb(_M.paperInk, words)),
          width: box,
          maxLines: 1,
        );
        canvas
          ..save()
          ..clipRect(Rect.fromLTWH(r.left + _K.textX, r.top, box, h));
        p.paint(
          canvas,
          Offset(
            r.left + _K.textX,
            r.top +
                (_K.fieldH - _K.textLine) / 2 +
                (_K.textLine - p.height) / 2,
          ),
        );
        canvas.restore();
      }
    });
  }

  void _plane(Canvas canvas, double t, PlaneGeo g) {
    final scene = s.scene;
    if (scene == null || !_M.stageOn(t) || !MeshPainter.ready(scene.mesh))
      return;
    final alpha = _M.stageAlpha(t);
    if (alpha <= .001) return;

    // the fold: every panel turned about its hinge (written only when its time changes)
    final ft = _M.foldTime(t);
    if (!identical(_foldedScene, scene) || ft != _foldedAt) {
      _foldedScene = scene;
      _foldedAt = ft;
      for (var i = 0; i < _M.hinges.length; i++) {
        final h = _M.hinges[i];
        final k = _M.easeInOutCubic(_M.seg(ft, h.from, h.to));
        _hinge(_hingeM[i], h, h.deg * math.pi / 180 * k);
        scene.setNodeTransform(h.node, _hingeM[i]);
      }
    }

    // metres per point: the sheet is g.sheetPt wide on screen; the camera sees g.h points of height
    final m = _M.sheetL / g.sheetPt;
    _camera.eyeZ = g.h * m / 2 / math.tan(_M.vfovDeg * math.pi / 360);

    // the pose: T(place on the plane z = 0) · Rx(-tilt) · Rz(heading) · Rx(90° + roll) · S
    final p = _pose;
    _M.poseAt(t, g, p);
    const r = math.pi / 180;
    _root
      ..setIdentity()
      ..translateByDouble((p.x - g.w / 2) * m, (g.h / 2 - p.y) * m, 0, 1)
      ..rotateX(-p.tilt * r)
      ..rotateZ(p.heading * r)
      ..rotateX((90 + p.roll) * r)
      ..scaleByDouble(p.scale, p.scale, p.scale, 1);
    scene.root = _root;
    final viewport = Rect.fromLTWH(0, 0, g.w, g.h);
    paintGroup(
      canvas,
      viewport,
      alpha,
      () => MeshPainter.paint(canvas, viewport, scene, _camera, lighting),
    );
  }

  /// T(pivot) · R(axis, angle) (Rodrigues), written into [m].
  static void _hinge(Matrix4 m, PlaneHinge h, double a) {
    final n = math.sqrt(h.ax * h.ax + h.ay * h.ay + h.az * h.az);
    final x = h.ax / n, y = h.ay / n, z = h.az / n;
    final c = math.cos(a), s = math.sin(a), C = 1 - c;
    // column-major
    m.setValues(
      x * x * C + c,
      y * x * C + z * s,
      z * x * C - y * s,
      0,
      x * y * C - z * s,
      y * y * C + c,
      z * y * C + x * s,
      0,
      x * z * C + y * s,
      y * z * C - x * s,
      z * z * C + c,
      0,
      h.px,
      h.py,
      h.pz,
      1,
    );
  }

  void _ghost(Canvas canvas, double t) {
    final o = _M.ghostOpacity(t) * .9;
    if (o <= .001) return;
    final c = Offset(l.sendX + _K.send / 2, l.sendY + _K.send / 2);
    const r = _K.dot / 2;
    paintAbout(canvas, c, () {
      canvas
        ..drawCircle(c, r, _fill..color = rgb(0xFFFFFF, .3 * o))
        ..drawCircle(
          c,
          r - .75,
          _stroke
            ..strokeWidth = 1.5
            ..color = rgb(0xFFFFFF, .66 * o),
        );
    }, scale: 1 - .16 * _M.ghostPressed(t));
  }

  @override
  bool shouldRepaint(_FrontPainter old) => old.l != l;
}
