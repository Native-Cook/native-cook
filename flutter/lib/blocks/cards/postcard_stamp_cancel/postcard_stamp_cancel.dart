import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'art.dart';
import 'motion.dart';

typedef _M = PostcardStampCancelMotion;
typedef _R = PostcardStampCancelResources;
typedef _Art = PostcardStampCancelArt;

final _cream = rgb(0xF3EBDA);
const _muted = Color.fromRGBO(243, 235, 218, .62);
final _amber = rgb(0xEDB262);

/// A travel journal's day page: a cream postcard on an indigo linen desk and a wooden duplex
/// handstamp on its ultramarine ink pad. Set the handstamp down on the stamp and the date ring and
/// five wavy bars print with real hand-stamp unevenness (one shader reading the rubber face as a
/// mask); the card jolts and the trip counter rolls from 12 to 13. Tap the card to turn it over to
/// its photo. Two seconds after the last touch everything returns within 0.9 s and the loop
/// restarts. With [autoPlay] the handstamp cancels the card and the card turns, every 9 s.
/// "Write another" and "Send card" only press, as in the source.
class PostcardStampCancel extends StatefulWidget {
  const PostcardStampCancel({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  static const loop = _M.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<PostcardStampCancel> createState() => _PostcardStampCancelState();
}

class _PostcardStampCancelState extends State<PostcardStampCancel>
    with SingleTickerProviderStateMixin, EngineClock {
  final _frame = ValueNotifier(0);
  final pose = PostcardStampCancelPose();
  final _rest = PostcardStampCancelPose();
  late final _painter = _Painter(this, _frame);

  // The finger's side: animation tracks and the hand-off between the loop and the finger.
  double? _autoStart;
  bool _owned = false, _touching = false, _returning = false;
  double _releasedAt = 0, _returnEnd = 0;
  double? _thumpAt;
  final _x = PscTrack(_M.padX),
      _y = PscTrack(_M.padY),
      _h = PscTrack(0),
      _squash = PscTrack(0);
  final _ink = PscTrack(0),
      _fade = PscTrack(1),
      _flip = PscTrack(0),
      _tilt = PscTrack(0),
      _count = PscTrack(0);

  int? _pointer;
  Offset _start = Offset.zero;
  bool? _grab;
  Offset _grabOffset = Offset.zero;
  int? _pressed;
  double _pressAt = -10, _releaseAt = -10;

  // Design space on screen.
  double k = 1, ox = 0, oy = 0;

  bool get _ready => _R.ready;
  bool get _auto =>
      widget.autoPlay && !reducedMotion && widget.previewTime == null;

  @override
  bool get moving =>
      widget.previewTime == null &&
      ((_auto && _ready) ||
          _owned ||
          _thumpAt != null ||
          now - _releaseAt < .6 ||
          _pressed != null);

  @override
  void initState() {
    super.initState();
    if (!_ready) {
      _R.load().then((_) {
        if (!mounted) return;
        _painter.dropPictures();
        _present();
        wake();
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
    _present();
  }

  void _fontsChanged() {
    if (_R.ready) _R.mask = _R.bakeMask();
    _painter.dropPictures();
    _frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _present();

  @override
  void didUpdateWidget(PostcardStampCancel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _autoStart = null;
    _present();
    wake();
  }

  @override
  void onTick(double now, double dt) {
    final thump = _thumpAt;
    if (thump != null && now >= thump) {
      _thumpAt = null;
      HapticFeedback.mediumImpact();
    }
    if (_pressed == null && now - _releaseAt >= .6) _releaseAt = -10;
    _present();
  }

  void _restPose(PostcardStampCancelPose out) =>
      reducedMotion ? _M.stillPose(out) : _M.autoPose(0, out);

  /// One frame: the pose to draw.
  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      _M.autoPose(preview % _M.loop, pose);
    } else {
      if (_owned) {
        if (!_touching && !_returning && now - _releasedAt >= 2)
          _startReturn(now);
        if (_returning && now >= _returnEnd) {
          _returning = false;
          _owned = false;
          _autoStart = now;
        }
      }
      if (_owned) {
        pose
          ..x = _x.value(now)
          ..y = _y.value(now)
          ..h = _h.value(now)
          ..squash = _squash.value(now)
          ..ink = _ink.value(now)
          ..fade = _fade.value(now)
          ..flip = _flip.value(now)
          ..tilt = _tilt.value(now)
          ..count = _count.value(now);
      } else if (reducedMotion) {
        _M.stillPose(pose);
      } else if (!_auto || !_ready) {
        _autoStart = null;
        _M.autoPose(0, pose);
      } else {
        final start = _autoStart ??= now;
        _M.autoPose(math.max(0, (now - start) % _M.loop), pose);
      }
    }
    _frame.value++;
  }

  /// A finger lands: the loop stops and the tracks take over from the frame on screen.
  void _takeOver() {
    _touching = true;
    if (_owned && !_returning) return;
    _x.set(pose.x);
    _y.set(pose.y);
    _h.set(pose.h);
    _squash.set(pose.squash);
    _ink.set(pose.ink);
    _fade.set(pose.fade);
    _flip.set(pose.flip % 360);
    _tilt.set(pose.tilt);
    _count.set(pose.count);
    _returning = false;
    _owned = true;
  }

  void _letGo() {
    _touching = false;
    _releasedAt = now;
  }

  /// The press over the stamp: drop, squash, ink spreads, lift, the count rolls.
  void _press() {
    _x.spring(_M.target.dx, now, damping: 18, stiffness: 220);
    _y.spring(_M.target.dy, now, damping: 18, stiffness: 220);
    _h.run(const [
      PscStep.timing(1.08, .09, pscOutQuad),
      PscStep.timing(0, .19, pscInOut),
      PscStep.timing(.85, .32, pscOut, .38),
    ], now);
    _thumpAt = now + .28;
    _squash.run(const [
      PscStep.timing(1, .17, pscInOutQuad, .28),
      PscStep.timing(0, .28),
    ], now);
    if (_ink.value(now) < 1) {
      _fade.set(1);
      _ink.timing(1, .45, now, curve: pscOut, delay: .28);
      _count.timing(1, .35, now, curve: pscInOut, delay: .9);
    }
    _tilt.run(const [
      PscStep.timing(-1.6, .07, pscInOutQuad, .28),
      PscStep.spring(0, damping: 6, stiffness: 260, mass: .6),
    ], now);
  }

  /// Home within 0.9 s: the tool flies back, the card turns writing side up, the ink clears.
  void _startReturn(double now) {
    _returning = true;
    _restPose(_rest);
    final r = _rest;
    _x.timing(r.x, .76, now, curve: pscInOut);
    _y.timing(r.y, .76, now, curve: pscInOut);
    _h.run(const [
      PscStep.timing(.7, .3),
      PscStep.timing(0, .46, pscInOut),
    ], now);
    _squash.timing(0, .2, now);
    _fade.timing(r.fade, .38, now);
    _flip.timing(0, .76, now, curve: pscInOut);
    _tilt.timing(0, .3, now);
    _count.timing(r.count, .76, now, curve: pscInOut);
    _ink.timing(r.ink, .38, now, delay: .4);
    _returnEnd = now + .78;
  }

  Offset _design(Offset local) =>
      Offset((local.dx - ox) / k, (local.dy - oy) / k);

  static const _buttons = [
    Rect.fromLTWH(16, 694, 151.7, 52),
    Rect.fromLTWH(16 + 151.7 + 12, 694, 197.3, 52),
  ];

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    final p = _design(e.localPosition);
    for (var i = 0; i < _buttons.length; i++) {
      if (_buttons[i].contains(p)) {
        _pointer = e.pointer;
        _pressed = i;
        _pressAt = now;
        wake();
        return;
      }
    }
    if (p.dy < 100 || p.dy > 680) return;
    _pointer = e.pointer;
    _start = p;
    // Only a touch that lands on the tool picks it up; anywhere else it may be a tap.
    final onTool =
        (p.dx - pose.x).abs() <= _M.toolW / 2 + 14 &&
        (p.dy - pose.y).abs() <= _M.toolH / 2 + 14;
    _grab = onTool;
    _grabOffset = Offset(pose.x - p.dx, pose.y - p.dy);
    if (onTool) {
      _takeOver();
      _h.spring(1, now, damping: 14, stiffness: 240);
      HapticFeedback.selectionClick();
    }
    wake();
    _present();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _grab != true) return;
    final p = _design(e.localPosition);
    _x.set(p.dx + _grabOffset.dx);
    _y.set(p.dy + _grabOffset.dy);
    _present();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (_pressed != null) {
      _pressed = null;
      _releaseAt = now;
      wake();
      return;
    }
    final grab = _grab;
    _grab = null;
    final p = _design(e.localPosition);
    if (grab == true) {
      if ((Offset(_x.value(now), _y.value(now)) - _M.target).distance < 64) {
        _press();
      } else {
        _h.timing(0, .26, now, curve: pscInOut);
      }
      _letGo();
    } else if (grab == false &&
        e is PointerUpEvent &&
        (p - _start).distance < 10 &&
        _M.card.contains(p)) {
      _flipCard();
    }
    wake();
    _present();
  }

  /// A tap on the card turns it over.
  void _flipCard() {
    _takeOver();
    _flip.spring(
      _flip.value(now) < 90 ? 180 : 0,
      now,
      damping: 16,
      stiffness: 120,
    );
    _letGo();
  }

  double pressScale(int i) {
    if (_pressed == i)
      return spring(
        1,
        .97,
        now - _pressAt,
        stiffness: springStiffness(.3),
        damping: .8,
      );
    if (_releaseAt < 0) return 1;
    return spring(
      .97,
      1,
      now - _releaseAt,
      stiffness: springStiffness(.3),
      damping: .8,
    );
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.dropPictures();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: rgb(0x14213A),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final room = size.height - insets.top - insets.bottom;
          k = math.min(
            math.min(size.width / _M.designW, room / _M.designH),
            1.15,
          );
          ox = (size.width - _M.designW * k) / 2;
          oy = insets.top + math.max(0, (room - _M.designH * k) / 2);
          Rect at(Rect r) => Rect.fromLTWH(
            ox + r.left * k,
            oy + r.top * k,
            r.width * k,
            r.height * k,
          );
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned.fromRect(
                rect: at(const Rect.fromLTWH(0, 100, _M.designW, 580)),
                child: Semantics(
                  container: true,
                  label:
                      'Postcard and postmark. Drag the postmark onto the stamp to cancel it.',
                  hint: 'Double tap to turn the card over',
                  onTap: widget.previewTime == null
                      ? () {
                          _flipCard();
                          wake();
                          _present();
                        }
                      : null,
                ),
              ),
              for (var i = 0; i < _buttons.length; i++)
                Positioned.fromRect(
                  rect: at(_buttons[i]),
                  child: Semantics(
                    container: true,
                    button: true,
                    label: i == 0 ? 'Write another' : 'Send card',
                    onTap: () {},
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s, Listenable frame) : super(repaint: frame);
  final _PostcardStampCancelState s;

  ui.Picture? _desk, _writing, _photo, _tool, _chrome;
  Size? _deskSize;
  double _deskK = 0;
  ui.FragmentShader? _shader;

  static final _fill = Paint();
  static final _line = Paint()..style = PaintingStyle.stroke;

  void dropPictures() {
    for (final p in [_desk, _writing, _photo, _tool, _chrome]) {
      p?.dispose();
    }
    _desk = _writing = _photo = _tool = _chrome = null;
  }

  static ui.Picture _record(void Function(Canvas) draw) {
    final recorder = ui.PictureRecorder();
    draw(Canvas(recorder));
    return recorder.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final k = s.k, ox = s.ox, oy = s.oy;
    if (_desk == null || _deskSize != size || _deskK != k) {
      _desk?.dispose();
      _desk = _record((c) => _Art.drawDesk(c, size, ox, oy, k));
      _deskSize = size;
      _deskK = k;
    }
    canvas.drawPicture(_desk!);
    final p = s.pose;
    canvas
      ..save()
      ..translate(ox, oy)
      ..scale(k);
    _header(canvas, p.count);
    _cardShadow(canvas, p);
    _card(canvas, p);
    canvas.drawPicture(_chrome ??= _record(_drawChrome));
    _toolAt(canvas, p);
    _actions(canvas);
    canvas.restore();
  }

  double _lifted(PostcardStampCancelPose p) =>
      math.sin(math.pi * math.min(180, p.flip % 180.001) / 180);

  void _cardShadow(Canvas canvas, PostcardStampCancelPose p) {
    final l = _lifted(p);
    final sx = math.max(.2, math.cos(p.flip * math.pi / 180).abs());
    const w = 345.0 - 12, h = 230.0 - 8;
    final a = 1 - .4 * l;
    canvas
      ..save()
      ..translate(_M.card.left + 6 + w / 2, _M.card.top + 10 + 10 * l + h / 2)
      ..scale(sx, 1);
    final shape = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: w, height: h),
      const Radius.circular(10),
    );
    canvas
      ..drawRRect(
        shape.shift(const Offset(0, 16)),
        _fill
          ..color = Color.fromRGBO(3, 6, 14, .55 * .35 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7.5),
      )
      ..drawRRect(
        shape.shift(const Offset(0, 2)),
        _fill
          ..color = Color.fromRGBO(3, 6, 14, .45 * .35 * a)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
      )
      ..drawRRect(
        shape,
        _fill
          ..maskFilter = null
          ..color = Color.fromRGBO(4, 8, 18, .35 * a),
      )
      ..restore();
  }

  void _card(Canvas canvas, PostcardStampCancelPose p) {
    final l = _lifted(p);
    final rad = p.flip * math.pi / 180;
    final front = math.cos(rad) >= 0;
    const c = Offset(345 / 2, 230 / 2);
    final m = Matrix4.translationValues(c.dx, c.dy, 0)
      ..multiply(Matrix4.identity()..setEntry(3, 2, -1 / 1200))
      ..multiply(Matrix4.rotationY(rad))
      ..multiply(Matrix4.diagonal3Values(1 + .04 * l, 1 + .04 * l, 1))
      ..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
    canvas
      ..save()
      ..translate(_M.card.left, _M.card.top - 10 * l)
      ..translate(c.dx, c.dy)
      ..rotate(p.tilt * math.pi / 180)
      ..translate(-c.dx, -c.dy)
      ..transform(m.storage);
    if (front) {
      canvas.drawPicture(
        _writing ??= _record((c) => _Art.drawWritingSide(c, _R.photo)),
      );
      final program = _R.ink, mask = _R.mask;
      if (program != null && mask != null && p.fade > .001) {
        final shader = _shader ??= program.fragmentShader();
        shader
          ..setFloat(0, _M.inkBox.width)
          ..setFloat(1, _M.inkBox.height)
          ..setFloat(2, p.ink)
          ..setFloat(3, p.fade)
          ..setFloat(4, .8)
          ..setFloat(5, -.5)
          ..setFloat(6, 3.7)
          ..setImageSampler(0, mask, filterQuality: FilterQuality.low);
        canvas
          ..save()
          ..translate(_M.inkBox.left, _M.inkBox.top)
          ..drawRect(
            Offset.zero & _M.inkBox.size,
            _fill
              ..maskFilter = null
              ..color = const Color(0xFFFFFFFF)
              ..shader = shader,
          )
          ..restore();
        _fill.shader = null;
      }
    } else {
      canvas
        ..translate(345, 0)
        ..scale(-1, 1)
        ..drawPicture(
          _photo ??= _record((c) => _Art.drawPhotoSide(c, _R.photo)),
        );
    }
    canvas.restore();
  }

  void _toolAt(Canvas canvas, PostcardStampCancelPose p) {
    final lift = p.h;
    final scale = (1 + .1 * lift) * (1 - .025 * p.squash);
    const tw = _M.toolW, th = _M.toolH;
    final full = Size(
      (tw + _M.toolPad * 2) * scale,
      (th + _M.toolPad * 2) * scale,
    );
    canvas..drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          p.x - tw * scale / 2 + 6 + 10 * lift,
          p.y - th * scale / 2 + 6 + 22 * lift,
          tw * scale,
          th * scale,
        ),
        const Radius.circular(14),
      ),
      _fill
        ..color = rgb(0x05070C, .42 - .16 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 + 14 * lift),
    );
    final second = .5 * (1 - math.min(1, lift * 3));
    if (second > .001) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(p.x - tw / 2, p.y - th / 2 + 2, tw, th),
          const Radius.circular(12),
        ),
        _fill
          ..color = rgb(0x05070C, second)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
      );
    }
    _fill.maskFilter = null;
    canvas
      ..save()
      ..translate(p.x - full.width / 2, p.y - full.height / 2)
      ..scale(scale)
      ..drawPicture(_tool ??= _record(_Art.drawTool))
      ..restore();
  }

  // Header: kicker, title with the trip counter, and the day's line.
  void _header(Canvas canvas, double count) {
    const left = 24.0, top = 8.0;
    final kicker = textPainter(
      'POSTMARKS',
      typeStyle(12, _amber, weight: FontWeight.w700, kerning: 2.4),
    );
    kicker.paint(canvas, const Offset(left, top));
    final title = textPainter(
      'Lisbon, day 4',
      typeStyle(32, _cream, weight: FontWeight.w800, kerning: -.6),
    );
    final rowTop = top + kicker.height + 2;
    final rowH = math.max(title.height, 32.0);
    title.paint(canvas, Offset(left, rowTop + (rowH - title.height) / 2));
    final sub = textPainter(
      'Tram 28 · Alfama · 24 October',
      typeStyle(14, _muted, weight: FontWeight.w500),
    );
    sub.paint(canvas, Offset(left, rowTop + rowH + 2));

    // The counter: SENT 1 and a column of digits rolling from 2 to 3.
    final sent = textPainter(
      'SENT',
      typeStyle(10, _muted, weight: FontWeight.w700, kerning: 1.4),
    );
    final digit = typeStyle(16, _cream, weight: FontWeight.w700, tabular: true);
    final one = textPainter('1', digit);
    final dw = textPainter('0', digit).width;
    final w = 12 + sent.width + 6 + one.width + dw + 12;
    final pill = Rect.fromLTWH(left + 345 - w, rowTop + (rowH - 32) / 2, w, 32);
    final shape = RSuperellipse.fromRectAndRadius(
      pill,
      const Radius.circular(16),
    );
    canvas
      ..drawRSuperellipse(
        shape,
        _fill..color = const Color.fromRGBO(243, 235, 218, .08),
      )
      ..drawRSuperellipse(
        shape,
        _line
          ..strokeWidth = .5
          ..color = const Color.fromRGBO(243, 235, 218, .22),
      );
    final cy = pill.center.dy;
    var x = pill.left + 12;
    sent.paint(canvas, Offset(x, cy - sent.height / 2));
    x += sent.width + 6;
    one.paint(canvas, Offset(x, cy - one.height / 2));
    x += one.width;
    final column = Rect.fromLTWH(x, cy - 11, dw, 22);
    canvas
      ..save()
      ..clipRect(column);
    final offset = -(2 + count) * 22;
    for (var d = 0; d < 5; d++) {
      final y = column.top + offset + d * 22;
      if (y < column.top - 22 || y > column.bottom) continue;
      final g = textPainter('$d', digit);
      g.paint(canvas, Offset(x + (dw - g.width) / 2, y + 11 - g.height / 2));
    }
    canvas.restore();
  }

  /// The hint and the postmark card on the right, under the tool's flight.
  void _drawChrome(Canvas canvas) {
    final hint = textPainter(
      'Drag the postmark onto the stamp · tap the card to turn it',
      typeStyle(12, _muted, weight: FontWeight.w500),
      width: 345,
      align: TextAlign.center,
    );
    hint.paint(canvas, const Offset(24, 362));

    const x0 = 214.0, y0 = 456.0, pad = 14.0;
    final lines = <(TextPainter, double)>[
      (
        textPainter(
          'TODAY’S POSTMARK',
          typeStyle(10, _amber, weight: FontWeight.w700, kerning: 1.4),
        ),
        0,
      ),
      (
        textPainter(
          'Lisboa · 24 Oct',
          _Art.georgia(18, _cream, italic: false, bold: true),
        ),
        3 + 2,
      ),
      (
        textPainter(
          'Ultramarine Nº 4 · 13:40',
          typeStyle(12, _muted, weight: FontWeight.w500, tabular: true),
        ),
        3,
      ),
    ];
    final last = textPainter(
      '3 of 5 cards for this trip',
      typeStyle(12, _muted, weight: FontWeight.w500, tabular: true),
    );
    var y = y0 + pad;
    final ys = <double>[];
    for (final (p, gap) in lines) {
      y += gap;
      ys.add(y);
      y += p.height;
    }
    final rule = y + 3 + 6;
    y = rule + .5 + 6 + 3;
    final lastY = y;
    final height = lastY + last.height + pad - y0;
    final card = RSuperellipse.fromRectAndRadius(
      Rect.fromLTWH(x0, y0, 163, height),
      const Radius.circular(18),
    );
    canvas
      ..drawRSuperellipse(
        card.shift(const Offset(0, 12)),
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, .3 * .07)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      )
      ..drawRSuperellipse(
        card,
        Paint()..color = const Color.fromRGBO(243, 235, 218, .07),
      )
      ..drawRSuperellipse(
        card,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..color = const Color.fromRGBO(243, 235, 218, .18),
      );
    for (var i = 0; i < lines.length; i++) {
      lines[i].$1.paint(canvas, Offset(x0 + pad, ys[i]));
    }
    canvas.drawRect(
      Rect.fromLTWH(x0 + pad, rule, 163 - pad * 2, .5),
      Paint()..color = const Color.fromRGBO(243, 235, 218, .2),
    );
    last.paint(canvas, Offset(x0 + pad, lastY));
  }

  static final _sendFace = Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      const Offset(0, 52),
      [rgb(0xF6CB86), rgb(0xEDB262), rgb(0xD38E3C)],
      [0, .55, 1],
    );
  static final _sendRim = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, 26), [
      const Color.fromRGBO(255, 246, 222, .6),
      const Color.fromRGBO(255, 246, 222, 0),
    ]);

  void _actions(Canvas canvas) {
    for (var i = 0; i < 2; i++) {
      final r = _PostcardStampCancelState._buttons[i];
      final scale = s.pressScale(i);
      canvas
        ..save()
        ..translate(r.center.dx, r.center.dy)
        ..scale(scale)
        ..translate(-r.width / 2, -r.height / 2);
      final shape = RRect.fromRectAndRadius(
        Offset.zero & r.size,
        const Radius.circular(26),
      );
      if (i == 0) {
        canvas
          ..drawRRect(
            shape,
            _fill..color = const Color.fromRGBO(243, 235, 218, .06),
          )
          ..drawRRect(
            shape.deflate(.5),
            _line
              ..strokeWidth = 1
              ..color = const Color.fromRGBO(243, 235, 218, .3),
          );
        final label = textPainter(
          'Write another',
          typeStyle(16, _cream, weight: FontWeight.w600),
        );
        label.paint(
          canvas,
          Offset((r.width - label.width) / 2, (r.height - label.height) / 2),
        );
      } else {
        canvas
          ..drawRRect(
            shape.shift(const Offset(0, 10)),
            _fill
              ..color = rgb(0xD38E3C, .3)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5.5),
          )
          ..drawRRect(
            shape.shift(const Offset(0, 1)),
            _fill
              ..color = const Color.fromRGBO(0, 0, 0, .4)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .5),
          )
          ..drawRRect(shape, _sendFace)
          ..drawRRect(shape.deflate(1), _sendRim);
        _fill.maskFilter = null;
        final label = textPainter(
          'Send card',
          typeStyle(16, rgb(0x2A1806), weight: FontWeight.w700),
        );
        label.paint(
          canvas,
          Offset((r.width - label.width) / 2, (r.height - label.height) / 2),
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
