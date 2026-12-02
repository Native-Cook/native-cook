import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _K = JellyAttachCapsuleMetrics;

abstract final class _C {
  static final capsule = rgb(0x5B2FF5);
  static final button = rgb(0x7B5BFA);
  static final field = rgb(0x7453F7);
  static final placeholder = rgb(0xB5A8FC);
  static const white = Color(0xFFFFFFFF);
}

enum JellyAttachCapsuleKind { video, camera, photo }

const _labels = ['Video', 'Camera', 'Photo'];

/// Violet message capsule made of jelly. A tap on its plus tilts and squashes the whole capsule,
/// turns the plus into a cross, dissolves the message field and pops three attachment buttons out
/// of the plus one after another; closing wobbles it the other way and wipes the field back in.
class JellyAttachCapsule extends StatefulWidget {
  const JellyAttachCapsule({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.placeholder = 'Message',
    this.onSend,
    this.onPick,
  });

  /// Opens the capsule, picks the camera and closes again in a loop, without opening the keyboard.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [JellyAttachCapsuleMetrics.loop]).
  final double? previewTime;
  final String placeholder;

  /// Called with the text when the keyboard's send key is pressed; the field clears.
  final ValueChanged<String>? onSend;

  /// Called when one of the three attachment buttons is tapped; the capsule closes after its pulse.
  final ValueChanged<JellyAttachCapsuleKind>? onPick;

  @override
  State<JellyAttachCapsule> createState() => JellyAttachCapsuleState();
}

class JellyAttachCapsuleState extends State<JellyAttachCapsule>
    with SingleTickerProviderStateMixin, EngineClock {
  final model = JellyAttachCapsuleModel();
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);

  /// True while the autoPlay script owns the capsule.
  bool playing = false;
  double _loopStart = 0, _loopT = 0;
  double? _resumeAt;
  bool _started = false;
  JellyAttachCapsuleModel? _preview;
  double? _previewAt;

  bool get auto => widget.autoPlay && !reducedMotion;

  JellyAttachCapsuleModel get shown {
    final t = widget.previewTime;
    if (t == null) return model;
    final p = t % _K.loop;
    if (_preview == null || _previewAt != p) {
      _previewAt = p;
      _preview = JellyAttachCapsuleModel.at(p, reduced: reducedMotion);
    }
    return _preview!;
  }

  double get clock => widget.previewTime == null ? now : _previewAt ?? 0;

  @override
  void initState() {
    super.initState();
    focus.addListener(_focusChanged);
    field.addListener(() => _frame.value++);
  }

  @override
  void didChangeDependencies() {
    // The model's flags must be set before the clock first asks `moving`.
    final reduced = MediaQuery.disableAnimationsOf(context);
    model.reduced = reduced;
    if (!_started) {
      _started = true;
      playing = widget.autoPlay && !reduced && widget.previewTime == null;
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(JellyAttachCapsule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _setPlaying(auto);
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    model.reduced = reduced;
    _preview = null;
    _setPlaying(auto);
  }

  @override
  void dispose() {
    focus.dispose();
    field.dispose();
    _frame.dispose();
    super.dispose();
  }

  void _setPlaying(bool on) {
    if (on == playing) return;
    playing = on && widget.previewTime == null;
    if (playing) {
      _loopStart = now;
      _loopT = 0;
    } else {
      model.releaseAll(now);
    }
    _frame.value++;
    wake();
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (playing || _resumeAt != null || !model.settled(now));

  @override
  void onTick(double now, double dt) {
    if (playing) {
      var t = now - _loopStart;
      while (t >= _K.loop) {
        model.playBetween(_loopT, _K.loop, _loopStart);
        _loopStart += _K.loop;
        _loopT = 0;
        t -= _K.loop;
      }
      model.playBetween(_loopT, t, _loopStart);
      _loopT = t;
    }
    model.tick(now);
    final resume = _resumeAt;
    if (resume != null && now >= resume) {
      _resumeAt = null;
      if (auto && !focus.hasFocus) {
        model.setOpen(false, now);
        field.clear();
        playing = true;
        _loopStart = now;
        _loopT = 0;
      }
    }
    _frame.value++;
  }

  /// Any touch stops the script; it comes back a few seconds after the last one.
  void _touch() {
    if (widget.previewTime != null) return;
    if (playing) {
      playing = false;
      model.releaseAll(now);
    }
    _resumeAt = auto ? now + _K.resumeAfter : null;
    wake();
  }

  void _focusChanged() {
    _touch();
    _frame.value++;
  }

  void _down(int index) {
    if (widget.previewTime != null) return;
    _touch();
    HapticFeedback.lightImpact();
    model.setHeld(index, true, now);
    _frame.value++;
    wake();
  }

  void _up(int index, {required bool fire}) {
    if (widget.previewTime != null) return;
    model.setHeld(index, false, now);
    if (fire) {
      if (index == 0) {
        toggle();
      } else {
        pickButton(index);
      }
    }
    _frame.value++;
    wake();
  }

  /// The plus: opens or closes the capsule.
  void toggle() {
    _touch();
    final next = !model.open;
    model.setOpen(next, now);
    if (next) focus.unfocus();
    _frame.value++;
    wake();
  }

  /// One of the three attachment buttons (1...3).
  void pickButton(int index) {
    if (!model.open) return;
    _touch();
    model.pick(index, now);
    _frame.value++;
    wake();
    widget.onPick?.call(JellyAttachCapsuleKind.values[index - 1]);
  }

  void _send(String _) {
    final sent = field.text;
    if (sent.isEmpty) return;
    field.clear();
    widget.onSend?.call(sent);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Message capsule',
      hint: 'The plus opens video, camera and photo attachments',
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: ValueListenableBuilder<int>(
          valueListenable: _frame,
          builder: (context, _, _) => _capsule(shown, clock),
        ),
      ),
    );
  }

  Widget _capsule(JellyAttachCapsuleModel m, double t) {
    final squash = m.squash(t);
    final tilt = m.tilt(t) * math.pi / 180;
    final c = const Offset(_K.width / 2, _K.height / 2);
    final a = Offset(_K.slot(0), _K.height / 2);
    // The jelly squashes about its middle and swings about the plus, where the finger is.
    final matrix = Matrix4.identity()
      ..translateByDouble(a.dx, a.dy, 0, 1)
      ..rotateZ(tilt)
      ..translateByDouble(c.dx - a.dx, c.dy - a.dy, 0, 1)
      ..scaleByDouble(1 + 0.6 * squash, 1 - squash, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
    final open = m.open;
    return Transform(
      transform: matrix,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          const Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _Body())),
          ),
          Positioned(
            left: _K.fieldX,
            top: _K.pad,
            height: _K.button,
            child: _field(m, t),
          ),
          Positioned.fill(
            child: IgnorePointer(child: CustomPaint(painter: _Buttons(m, t))),
          ),
          for (var i = 3; i >= 0; i--)
            Positioned(
              left: m.centerX(i, t) - _K.button / 2,
              top: _K.pad,
              width: _K.button,
              height: _K.button,
              child: IgnorePointer(
                ignoring: i > 0 && !open,
                child: ExcludeSemantics(
                  excluding: i > 0 && !open,
                  child: Semantics(
                    container: true,
                    button: true,
                    label: i == 0
                        ? (open ? 'Close attachments' : 'Attach')
                        : _labels[i - 1],
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapDown: (_) => _down(i),
                      onTapUp: (_) => _up(i, fire: true),
                      onTapCancel: () => _up(i, fire: false),
                      child: const SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _field(JellyAttachCapsuleModel m, double t) {
    final wipe = m.wipe(t);
    final sheen = m.sheen(t);
    final width = _K.fieldWidth * wipe;
    final style = typeStyle(15, _C.white);
    return IgnorePointer(
      ignoring: m.open,
      child: ExcludeSemantics(
        excluding: m.open,
        child: Opacity(
          opacity: clamp01(m.fade(t)),
          child: SizedBox(
            width: width,
            height: _K.button,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(
                math.min(width, _K.button) / 2,
              ),
              child: OverflowBox(
                alignment: Alignment.centerLeft,
                minWidth: _K.fieldWidth,
                maxWidth: _K.fieldWidth,
                child: Stack(
                  children: [
                    Positioned.fill(child: ColoredBox(color: _C.field)),
                    Positioned(
                      left: 16,
                      right: 16,
                      top: 0,
                      bottom: 0,
                      child: Stack(
                        alignment: Alignment.centerLeft,
                        children: [
                          if (field.text.isEmpty)
                            IgnorePointer(
                              child: Text(
                                widget.placeholder,
                                maxLines: 1,
                                softWrap: false,
                                style: style.copyWith(color: _C.placeholder),
                              ),
                            ),
                          Semantics(
                            label: widget.placeholder,
                            child: EditableText(
                              controller: field,
                              focusNode: focus,
                              maxLines: 1,
                              style: style,
                              cursorColor: _C.white,
                              backgroundCursorColor: _C.placeholder,
                              textInputAction: TextInputAction.send,
                              onSubmitted: _send,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (sheen < 1)
                      Positioned(
                        left:
                            -_K.sheenWidth +
                            (_K.fieldWidth + _K.sheenWidth) * sheen,
                        top: 0,
                        bottom: 0,
                        width: _K.sheenWidth,
                        child: const IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  Color(0x00FFFFFF),
                                  Color(0x4DFFFFFF),
                                  Color(0x00FFFFFF),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The capsule and its soft shadow of its own colour.
class _Body extends CustomPainter {
  const _Body();

  @override
  void paint(Canvas canvas, Size size) {
    const rect = Rect.fromLTWH(0, 0, _K.width, _K.height);
    final shadow = const Rect.fromLTWH(14, 24, _K.width - 28, _K.height - 12);
    canvas.drawRRect(
      RRect.fromRectAndRadius(shadow, Radius.circular(shadow.height / 2)),
      Paint()
        ..color = _C.capsule.withValues(alpha: .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(_K.height / 2)),
      Paint()..color = _C.capsule,
    );
  }

  @override
  bool shouldRepaint(_Body oldDelegate) => false;
}

/// The plus and the three attachment buttons, in Swift's ZStack order (plus on top).
class _Buttons extends CustomPainter {
  _Buttons(this.m, this.t);

  final JellyAttachCapsuleModel m;
  final double t;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _glyphs = [for (var i = 0; i < 3; i++) _glyph(i)];
  static final _plus = Path()
    ..moveTo(9, 3.8)
    ..lineTo(9, 14.2)
    ..moveTo(3.8, 9)
    ..lineTo(14.2, 9);

  @override
  void paint(Canvas canvas, Size size) {
    const cy = _K.pad + _K.button / 2;
    for (var i = 1; i <= 3; i++) {
      final opacity = clamp01(m.shown[i - 1].at(t));
      if (opacity <= .001) continue;
      final pulse = m.pulse(i, t);
      final scale =
          m.press[i].at(t) *
          (m.reduced ? 1 : 1 + _K.pulse * math.sin(math.pi * pulse)) *
          (m.reduced ? 1 : m.grow[i - 1].at(t));
      final c = Offset(m.centerX(i, t), cy);
      paintGroup(
        canvas,
        Rect.fromCircle(center: c, radius: 40),
        opacity,
        () => paintAbout(canvas, c, scale: scale, () {
          canvas.drawCircle(c, _K.button / 2, _fill..color = _C.button);
          // A ring leaves the button that was picked.
          final ring = 0.6 * (1 - pulse);
          if (ring > .001) {
            paintAbout(canvas, c, scale: 1 + 0.5 * pulse, () {
              canvas.drawCircle(
                c,
                _K.button / 2,
                _stroke
                  ..strokeWidth = 1.5
                  ..color = _C.white.withValues(alpha: ring),
              );
            });
          }
          canvas
            ..save()
            ..translate(c.dx - 9, c.dy - 9);
          canvas.drawPath(
            _glyphs[i - 1],
            _stroke
              ..strokeWidth = 1.5
              ..color = _C.white,
          );
          canvas.restore();
        }),
      );
    }
    final c = Offset(_K.slot(0), cy);
    paintAbout(canvas, c, scale: m.press[0].at(t), () {
      canvas.drawCircle(c, _K.button / 2, _fill..color = _C.button);
      paintAbout(canvas, c, rotation: m.turn.at(t) * math.pi / 4, () {
        canvas
          ..save()
          ..translate(c.dx - 9, c.dy - 9);
        canvas.drawPath(
          _plus,
          _stroke
            ..strokeWidth = 1.8
            ..color = _C.white,
        );
        canvas.restore();
      });
    });
  }

  /// An outline icon in an 18-point box: a rounded box, an optional round lens, one open line.
  static Path _glyph(int kind) {
    final p = Path();
    void line(List<double> xy) {
      p.moveTo(xy[0], xy[1]);
      for (var i = 2; i < xy.length; i += 2) {
        p.lineTo(xy[i], xy[i + 1]);
      }
    }

    void lens(double x, double y, double r) =>
        p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    switch (kind) {
      case 0: // Video camera: the body and the flared lens at its right.
        p.addRRect(
          RRect.fromLTRBR(2.2, 5, 11.8, 13, const Radius.circular(2.2)),
        );
        line([11.8, 8.2, 15.8, 5.9, 15.8, 12.1, 11.8, 9.8]);
      case 1: // Photo camera: the body, the hump of the viewfinder, the lens.
        p.addRRect(
          RRect.fromLTRBR(2.2, 5.4, 15.8, 14.8, const Radius.circular(2.4)),
        );
        lens(9, 10.1, 2.5);
        line([6.4, 5.4, 7.4, 3.4, 10.6, 3.4, 11.6, 5.4]);
      default: // Picture: the frame, the sun, the hills.
        p.addRRect(
          RRect.fromLTRBR(2.8, 2.8, 15.2, 15.2, const Radius.circular(2.8)),
        );
        lens(6.7, 6.7, 1.3);
        line([3.2, 12.6, 6.9, 9.3, 9.8, 11.9, 11.7, 10.4, 14.8, 13]);
    }
    return p;
  }

  @override
  bool shouldRepaint(_Buttons oldDelegate) => true;
}
