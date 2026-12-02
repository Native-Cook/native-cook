import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'motion.dart';

typedef _M = StampMotion;
typedef _T = StampTheme;
typedef _P = StampPostmarkSpec;

const _dir = 'lib/blocks/pickers/stamp_diary_calendar';

/// The shaders, the nine illustrations (420 px and a 192 px copy for the cell stamps) and the
/// postmarks of the seven memory days, loaded once.
abstract final class StampDiaryCalendarResources {
  static ui.FragmentProgram? stamp, shadow;
  static final full = <ui.Image>[], small = <ui.Image>[];
  static final postmarks = <int, ui.Image>{};
  static ui.Image? blank;
  static Future<void>? _loading;

  static bool get ready => stamp != null && blank != null;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    final programs = await Future.wait([
      ui.FragmentProgram.fromAsset('$_dir/stamp_diary_calendar.frag'),
      ui.FragmentProgram.fromAsset('$_dir/stamp_diary_calendar_shadow.frag'),
    ]);
    for (var i = 1; i <= 9; i++) {
      final data = await rootBundle.load(
        '$_dir/assets/StampDiaryCalendar-stamp-0$i.jpg',
      );
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      full.add(
        (await (await ui.instantiateImageCodec(
          bytes,
          targetWidth: 420,
          targetHeight: 420,
        )).getNextFrame()).image,
      );
      small.add(
        (await (await ui.instantiateImageCodec(
          bytes,
          targetWidth: 192,
          targetHeight: 192,
        )).getNextFrame()).image,
      );
    }
    for (final m in StampData.memories) {
      postmarks[m.day] = postmark(m.day, 5, 2026);
    }
    final recorder = ui.PictureRecorder();
    Canvas(recorder);
    blank = recorder.endRecording().toImageSync(1, 1);
    shadow = programs[1];
    stamp = programs[0];
  }

  static TextPainter _glyphs(String text, double size) => textPainter(
    text,
    TextStyle(
      fontFamily: 'Helvetica',
      fontFamilyFallback: const ['Helvetica Neue', 'Arial'],
      fontWeight: FontWeight.bold,
      fontSize: size,
      color: const Color(0xFF000000),
    ),
  );

  static void _arcText(
    Canvas canvas,
    String text,
    double radius,
    double centerAngle,
    bool bottom,
  ) {
    const tracking = 2.0;
    final chars = text.split('');
    var total = -tracking;
    for (final ch in chars) {
      total += _glyphs(ch, _P.arcFont).width + tracking;
    }
    var along = -total / 2;
    for (final ch in chars) {
      final glyph = _glyphs(ch, _P.arcFont);
      final mid = along + glyph.width / 2;
      final angle = centerAngle + (bottom ? -1 : 1) * (mid / radius);
      canvas.save();
      canvas.translate(
        _P.ringX + math.cos(angle) * radius,
        _P.ringY + math.sin(angle) * radius,
      );
      canvas.rotate(angle + (bottom ? -math.pi / 2 : math.pi / 2));
      paintBaseline(canvas, glyph, -glyph.width / 2, _P.arcFont * .36);
      canvas.restore();
      along += glyph.width + tracking;
    }
  }

  /// The postmark of a day (postmark.ts): a double ring with "MAY · 2026" and "STAMP DIARY" around it,
  /// the day in the middle and four wavy lines to its left. Only the alpha is used; the strokes carry a
  /// baked soft edge (blur sigma 2.2 px) so the shader can thin or bleed the ink with one threshold.
  static ui.Image postmark(int day, int month, int year) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const box = Rect.fromLTWH(0, 0, 512, 256);
    canvas.saveLayer(
      box,
      Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _P.softness,
          sigmaY: _P.softness,
        ),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFF000000);
    const ring = Offset(_P.ringX, _P.ringY);
    canvas.drawCircle(ring, _P.outer, stroke..strokeWidth = _P.outerStroke);
    canvas.drawCircle(ring, _P.inner, stroke..strokeWidth = _P.innerStroke);
    const textRadius = (_P.outer + _P.inner) / 2;
    final top =
        '${_T.monthNames[month - 1].substring(0, 3).toUpperCase()} · $year';
    _arcText(canvas, top, textRadius, -math.pi / 2, false);
    _arcText(canvas, 'STAMP DIARY', textRadius, math.pi / 2, true);
    final label = _glyphs('$day', _P.dayFont);
    paintBaseline(
      canvas,
      label,
      _P.ringX - label.width / 2,
      _P.ringY + _P.dayFont * .36,
    );
    stroke.strokeWidth = _P.waveStroke;
    for (var i = 0; i < _P.waves; i++) {
      final y = _P.ringY + (i - (_P.waves - 1) / 2) * _P.waveGap;
      final path = Path()..moveTo(_P.waveFrom, y);
      for (var x = _P.waveFrom; x <= _P.waveTo; x += 4) {
        path.lineTo(
          x,
          y +
              math.sin((x - _P.waveFrom) / _P.waveLength * 2 * math.pi) *
                  _P.waveAmp,
        );
      }
      canvas.drawPath(path, stroke);
    }
    canvas.restore();
    return recorder.endRecording().toImageSync(_P.width, _P.height);
  }
}

/// Reference points -> screen points of the current layout.
class _Space {
  double s = 1, oy = 0, width = 0, height = 0;
  double x(double ref) => ref * s;
  double y(double ref) => oy + ref * s;
}

/// A calendar whose memories are postage stamps: May 12 peels off its cell, flutters up into the
/// collage, is postmarked, and flies home. Tap a memory to play it, drag one to peel it by hand,
/// tap a landed stamp to send it home; the month menu leaves May 2026.
class StampDiaryCalendar extends StatefulWidget {
  const StampDiaryCalendar({super.key, this.autoPlay = true, this.previewTime});

  static const loop = StampMotion.loop;
  final bool autoPlay;
  final double? previewTime;

  @override
  State<StampDiaryCalendar> createState() => StampDiaryCalendarState();
}

class StampDiaryCalendarState extends State<StampDiaryCalendar>
    with SingleTickerProviderStateMixin, EngineClock {
  final controller = StampController();
  final frame = ValueNotifier(0);
  final previewPose = StampPose();
  final _previewCurl = StampCurl();
  StampMonth month = _M.may2026;
  int actorMemory = StampController.autoMemory, emptyDay = 0;
  bool menuOpen = false, screenReader = false;
  final _space = _Space();
  int? _pointer;
  Offset _origin = Offset.zero, _previous = Offset.zero;
  double _previousTime = 0, _velocityY = 0;

  StampPose get pose =>
      widget.previewTime == null ? controller.pose : previewPose;

  @override
  bool get moving => widget.previewTime == null && controller.isRunning(now);

  @override
  void initState() {
    super.initState();
    controller.onActor = (memory) => actorMemory = memory;
    controller.onEmptyDay = (day) => emptyDay = day;
    controller.onHaptic = (kind) => switch (kind) {
      StampHaptic.selection => HapticFeedback.selectionClick(),
      StampHaptic.light => HapticFeedback.lightImpact(),
      StampHaptic.medium => HapticFeedback.mediumImpact(),
    };
    final resources = StampDiaryCalendarResources.load();
    if (!StampDiaryCalendarResources.ready) {
      resources.then((_) {
        if (mounted) setState(() {});
      });
    }
    _preview();
  }

  void _configure() {
    controller.autoOn = widget.autoPlay && !reducedMotion && !screenReader;
    controller.quiet = reducedMotion;
    controller.may = _M.isMay2026(month);
    actorMemory = controller.memory;
    wake();
  }

  void _preview() {
    final t = widget.previewTime;
    if (t == null) return;
    _M.detachCurl(StampController.autoMemory, _previewCurl);
    _M.storyPose(
      StampController.autoMemory,
      reducedMotion ? 0 : t % _M.loop,
      _previewCurl,
      previewPose,
    );
  }

  @override
  void didChangeDependencies() {
    screenReader = MediaQuery.accessibleNavigationOf(context);
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(StampDiaryCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    _preview();
    if (oldWidget.autoPlay != widget.autoPlay) _configure();
    frame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _preview();
  }

  @override
  void onTick(double now, double dt) {
    controller.tick(now);
    frame.value++;
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  void _after() {
    wake();
    frame.value++;
  }

  // touch

  void _down(PointerDownEvent e) {
    if (_pointer != null || widget.previewTime != null) return;
    _pointer = e.pointer;
    _origin = _previous = e.localPosition;
    _previousTime = e.timeStamp.inMicroseconds / 1e6;
    _velocityY = 0;
    controller.touchBegan(
      e.localPosition.dx / _space.s,
      (e.localPosition.dy - _space.oy) / _space.s,
      now,
    );
    _after();
  }

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    final time = e.timeStamp.inMicroseconds / 1e6;
    final dt = math.max(1 / 240, time - _previousTime);
    final weight = 1 - math.exp(-dt / .035);
    _velocityY +=
        ((e.localPosition.dy - _previous.dy) / dt - _velocityY) * weight;
    _previous = e.localPosition;
    _previousTime = time;
    final t = e.localPosition - _origin;
    controller.touchMoved(t.dx / _space.s, t.dy / _space.s, now);
    _after();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    if (e.timeStamp.inMicroseconds / 1e6 - _previousTime > .1) _velocityY = 0;
    controller.touchEnded(_velocityY / _space.s, now);
    _after();
  }

  // header and menu

  void _close() {
    controller.sendHome(now);
    _after();
  }

  void _openMenu() {
    setState(() => menuOpen = true);
    HapticFeedback.selectionClick();
  }

  void _closeMenu() => setState(() => menuOpen = false);

  void _go(StampMonth next) {
    setState(() {
      menuOpen = false;
      month = next;
      emptyDay = 0;
    });
    controller.may = _M.isMay2026(next);
    HapticFeedback.selectionClick();
    _after();
  }

  void _select(int day) {
    controller.select(day, month, now);
    _after();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final dpr = View.maybeOf(context)?.devicePixelRatio ?? 3;
    return ColoredBox(
      color: const Color(0xFF0B0B0B),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final sp = _space
            ..width = size.width
            ..height = size.height
            ..s = size.width / _T.refWidth;
          sp.oy = top - _T.refSafeTop * sp.s;
          final s = sp.s;
          final count = _M.daysIn(month);
          final may = _M.isMay2026(month);
          final headerTop = sp.y(_T.headerCenterY - _T.headerSize / 2);
          final name = _T.monthNames[month.month - 1];
          return Stack(
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: _up,
                  onPointerCancel: _up,
                  child: ExcludeSemantics(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _StampPainter(
                        this,
                        sp,
                        month,
                        dpr,
                        StampDiaryCalendarResources.ready,
                      ),
                    ),
                  ),
                ),
              ),
              for (var day = 1; day <= count; day++)
                Positioned(
                  left: _M.cellColumn(day, month) * _T.columnWidth * s,
                  top: sp.y(_T.gridTop + _M.cellRow(day, month) * _T.rowHeight),
                  width: _T.columnWidth * s,
                  height: _T.rowHeight * s,
                  child: Semantics(
                    container: true,
                    button: true,
                    label:
                        '$name $day, ${month.year}${may && _M.memoryIndex(day, month) >= 0 ? ', memory' : ''}',
                    onTap: () => _select(day),
                    child: const SizedBox.expand(),
                  ),
                ),
              // The title's tap area: year and month open the menu.
              Positioned(
                right: _T.titleInset * s,
                top: sp.y(_T.yearBaseline - _T.yearSize),
                width: 150 * s,
                height:
                    (_T.monthBaseline + 10 - (_T.yearBaseline - _T.yearSize)) *
                    s,
                child: Semantics(
                  button: true,
                  label: '$name ${month.year}. Choose month.',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _openMenu,
                  ),
                ),
              ),
              Positioned(
                left: (_T.headerCenterInset - _T.headerSize / 2) * s,
                top: headerTop,
                child: _HeaderButton(
                  s: s,
                  label: 'Close',
                  dots: false,
                  onTap: _close,
                ),
              ),
              Positioned(
                left:
                    (_T.refWidth - _T.headerCenterInset - _T.headerSize / 2) *
                    s,
                top: headerTop,
                child: _HeaderButton(
                  s: s,
                  label: 'Choose month',
                  dots: true,
                  onTap: _openMenu,
                ),
              ),
              Positioned.fill(
                child: _StampMenu(
                  s: s,
                  top: sp.y(_T.headerCenterY + _T.headerSize / 2 + _T.menuGap),
                  right: (_T.headerCenterInset - _T.headerSize / 2) * s,
                  month: month,
                  open: menuOpen,
                  reduceMotion: reducedMotion,
                  onClose: _closeMenu,
                  onPick: _go,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// The pin's smoked glass: a dark blur of what is behind under a dark tint.
class _Glass extends StatelessWidget {
  const _Glass({required this.radius, required this.fill, required this.child});
  final double radius;
  final Color fill;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radius),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
      child: ColoredBox(color: fill, child: child),
    ),
  );
}

/// A header circle: close (x) or the month menu (...). Pressed, it scales to 0.97.
class _HeaderButton extends StatefulWidget {
  const _HeaderButton({
    required this.s,
    required this.label,
    required this.dots,
    required this.onTap,
  });
  final double s;
  final String label;
  final bool dots;
  final VoidCallback onTap;

  @override
  State<_HeaderButton> createState() => _HeaderButtonState();
}

class _HeaderButtonState extends State<_HeaderButton> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final size = _T.headerSize * widget.s;
    return Semantics(
      button: true,
      label: widget.label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => pressed = true),
        onTapUp: (_) => setState(() => pressed = false),
        onTapCancel: () => setState(() => pressed = false),
        onTap: widget.onTap,
        child: Transform.scale(
          scale: pressed ? .97 : 1,
          child: _Glass(
            radius: _T.headerRadius * widget.s,
            fill: const Color.fromRGBO(36, 36, 36, .55),
            child: CustomPaint(
              size: Size.square(size),
              painter: _IconPainter(widget.s, widget.dots),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.s, this.dots);
  final double s;
  final bool dots;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0xFFFFFFFF);
    if (dots) {
      for (final i in const [-1.0, 0.0, 1.0]) {
        canvas.drawCircle(
          Offset((22 + i * _T.dotGap) * s, 21.5 * s),
          _T.dot / 2 * s,
          paint,
        );
      }
      return;
    }
    const g = _T.closeGlyph / 2;
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = _T.closeStroke * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset((22 - g) * s, (22 - g) * s),
      Offset((22 + g) * s, (22 + g) * s),
      paint,
    );
    canvas.drawLine(
      Offset((22 + g) * s, (22 - g) * s),
      Offset((22 - g) * s, (22 + g) * s),
      paint,
    );
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.s != s || old.dots != dots;
}

/// The month menu: a smoked-glass card under the ... circle with the neighbouring months and, away
/// from May 2026, a way back. Reduce Motion: a fade only.
class _StampMenu extends StatelessWidget {
  const _StampMenu({
    required this.s,
    required this.top,
    required this.right,
    required this.month,
    required this.open,
    required this.reduceMotion,
    required this.onClose,
    required this.onPick,
  });
  final double s, top, right;
  final StampMonth month;
  final bool open, reduceMotion;
  final VoidCallback onClose;
  final void Function(StampMonth) onPick;

  static const _curve = Cubic(.23, 1, .32, 1);

  @override
  Widget build(BuildContext context) {
    String name(StampMonth m) => '${_T.monthNames[m.month - 1]} ${m.year}';
    final prev = _M.addMonths(month, -1), next = _M.addMonths(month, 1);
    final items = <(String, String, VoidCallback)>[
      ('Previous month', 'Previous month, ${name(prev)}', () => onPick(prev)),
      ('Next month', 'Next month, ${name(next)}', () => onPick(next)),
      if (!_M.isMay2026(month))
        ('Back to May 2026', 'Back to May 2026', () => onPick(_M.may2026)),
      ('Cancel', 'Cancel', onClose),
    ];
    final duration = Duration(
      milliseconds: ((open ? _T.menuIn : _T.menuOut) * 1000).round(),
    );
    return IgnorePointer(
      ignoring: !open,
      child: ExcludeSemantics(
        excluding: !open,
        child: Stack(
          children: [
            Positioned.fill(
              child: Semantics(
                button: true,
                label: 'Close menu',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onClose,
                ),
              ),
            ),
            Positioned(
              top: top,
              right: right,
              width: _T.menuWidth * s,
              child: AnimatedOpacity(
                opacity: open ? 1 : 0,
                duration: duration,
                curve: _curve,
                child: AnimatedScale(
                  scale: reduceMotion || open ? 1 : _T.menuScaleFrom,
                  alignment: Alignment.topRight,
                  duration: duration,
                  curve: _curve,
                  child: _Glass(
                    radius: _T.menuRadius * s,
                    fill: const Color.fromRGBO(30, 30, 30, .6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < items.length; i++)
                          _MenuRow(s: s, item: items[i], divider: i > 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuRow extends StatefulWidget {
  const _MenuRow({required this.s, required this.item, required this.divider});
  final double s;
  final (String, String, VoidCallback) item;
  final bool divider;

  @override
  State<_MenuRow> createState() => _MenuRowState();
}

class _MenuRowState extends State<_MenuRow> {
  bool pressed = false;

  @override
  Widget build(BuildContext context) {
    final (label, a11y, action) = widget.item;
    final s = widget.s;
    return Semantics(
      button: true,
      label: a11y,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => pressed = true),
        onTapUp: (_) => setState(() => pressed = false),
        onTapCancel: () => setState(() => pressed = false),
        onTap: action,
        child: Opacity(
          opacity: pressed ? .6 : 1,
          child: Container(
            height: _T.menuRow * s,
            padding: EdgeInsets.symmetric(horizontal: _T.menuPadX * s),
            alignment: Alignment.centerLeft,
            decoration: widget.divider
                ? const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0x1AFFFFFF), width: 1 / 3),
                    ),
                  )
                : null,
            child: Text(
              label,
              style: typeStyle(
                _T.menuTextSize * s,
                const Color(0xFFFFFFFF),
                weight: label == 'Cancel' ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Everything painted: the backdrop, the day numbers and titles, the collage, the cell stamps and the
/// moving stamp with its shadow.
class _StampPainter extends CustomPainter {
  _StampPainter(this.state, this.space, this.month, this.dpr, this.ready)
    : super(repaint: state.frame);
  final StampDiaryCalendarState state;
  final _Space space;
  final StampMonth month;
  final double dpr;
  final bool ready;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _T.selectionLine;
  static final _proj = StampProjection();
  static final _flatCurl = StampCurl();

  // Per state: one shader per stamp drawn in a frame.
  static final _shaders = Expando<_Shaders>();

  static const _page = Color(0xFF0B0B0B);
  static const _heroLine = Color(0x0DFFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    final sp = space;
    _backdrop(canvas, size);
    _text(canvas);
    final may = _M.isMay2026(month);
    final pose = state.pose;
    final actor = state.widget.previewTime == null
        ? state.actorMemory
        : StampController.autoMemory;
    if (may) _reveal(canvas, pose);
    if (state.emptyDay > 0 && state.emptyDay <= _M.daysIn(month)) {
      final alpha = state.controller.emptyAlpha(state.now);
      if (alpha > 0) _ring(canvas, state.emptyDay, alpha);
    }
    if (!may || !ready) return;
    final shaders = _shaders[state] ??= _Shaders();
    shaders.layout(sp, dpr);
    // The collage, dimmed and nudged as a whole.
    canvas.save();
    final q = _M.landingQuad(pose.memory);
    final ax = sp.x(q.x + q.w / 2), ay = sp.y(q.y + q.h / 2);
    canvas.translate(ax, ay);
    canvas.scale(1 - pose.pileNudge);
    canvas.translate(-ax, -ay);
    final d = pose.pileDim;
    _fill.colorFilter = d == 1
        ? null
        : ColorFilter.matrix([
            d,
            0,
            0,
            0,
            0,
            0,
            d,
            0,
            0,
            0,
            0,
            0,
            d,
            0,
            0,
            0,
            0,
            0,
            1,
            0,
          ]);
    final pile = shaders.pile!;
    canvas.drawImageRect(
      pile,
      Rect.fromLTWH(0, 0, pile.width.toDouble(), pile.height.toDouble()),
      shaders.pileRect,
      _fill..filterQuality = FilterQuality.medium,
    );
    _fill.colorFilter = null;
    canvas.restore();
    // The cell stamps, the one that is out hidden.
    for (var i = 0; i < StampData.memories.length; i++) {
      if (pose.active == 1 && pose.memory == i && actor == i) continue;
      canvas.drawRect(shaders.cellRects[i], _fill..shader = shaders.cells[i]);
    }
    _fill.shader = null;
    if (pose.active == 1 && pose.memory == actor && pose.opacity > 0)
      _actor(canvas, shaders, pose, actor);
  }

  void _actor(Canvas canvas, _Shaders shaders, StampPose p, int actor) {
    final sp = space;
    shaders.bindActor(actor);
    final pad = _M.stampPad * math.max(p.w, p.h);
    const depth = _M.perspective;
    final opacity = p.opacity * p.opacity * (.2 + .35 * p.height);
    final sigma = 2 + 12 * p.height;
    _proj.set(
      cx: p.cx + 5 + 9 * p.height,
      cy: p.cy + 8 + 16 * p.height,
      skew: p.skew,
      rotX: p.rotX * .6,
      rotY: p.rotY * .6,
      rotZ: p.rotZ,
      sx: p.lift * .97,
      sy: p.lift * .97,
      depth: depth,
    );
    final shadow = shaders.shadow;
    final shadowRect = _setView(
      shadow,
      _proj,
      p.w / 2 + 3.2 * sigma,
      p.h / 2 + 3.2 * sigma,
      0,
    );
    shadow
      ..setFloat(16, p.w)
      ..setFloat(17, p.h)
      ..setFloat(18, sigma)
      ..setFloat(19, opacity);
    canvas.drawRect(shadowRect, _fill..shader = shadow);
    _proj.set(
      cx: p.cx,
      cy: p.cy,
      skew: p.skew,
      rotX: p.rotX,
      rotY: p.rotY,
      rotZ: p.rotZ,
      sx: p.lift * p.sx,
      sy: p.lift * p.sy,
      depth: depth,
    );
    final stamp = shaders.actor;
    final rect = _setStamp(
      stamp,
      _proj,
      sp,
      halfWidth: p.w / 2 + pad,
      halfHeight: p.h / 2 + pad,
      w: p.w,
      h: p.h,
      aa: .7 / (3 * sp.s * math.max(.5, p.lift)),
      dim: 1,
      holes: _M.holesDown(_M.landingQuad(actor)),
      artSide: 420,
      markWidth: _P.width.toDouble(),
      markHeight: _P.height.toDouble(),
      shadow: p.peelShadow,
      curl: p.curl,
      sheenPos: p.sheenPos,
      sheenAmt: p.sheenAmt,
      inkWet: p.inkWet,
      inkOn: p.inkOn,
      inkSpread: p.inkSpread,
      inkThreshold: p.inkThreshold,
    );
    _fill.shader = stamp;
    if (p.opacity < 1) {
      paintGroup(canvas, rect, p.opacity, () => canvas.drawRect(rect, _fill));
    } else {
      canvas.drawRect(rect, _fill);
    }
    _fill.shader = null;
  }

  /// Sets the view and the inverse rows (16 floats) and answers the screen rect the stamp covers.
  static Rect _setView(
    ui.FragmentShader shader,
    StampProjection proj,
    double halfW,
    double halfH,
    double margin,
  ) {
    final sp = _current!;
    proj.bounds(halfW, halfH);
    shader
      ..setFloat(0, 0)
      ..setFloat(1, -sp.oy)
      ..setFloat(2, sp.s)
      ..setFloat(3, 0);
    for (var row = 0; row < 3; row++) {
      shader
        ..setFloat(4 + row * 4, proj.inv[row * 3])
        ..setFloat(5 + row * 4, proj.inv[row * 3 + 1])
        ..setFloat(6 + row * 4, proj.inv[row * 3 + 2])
        ..setFloat(7 + row * 4, 0);
    }
    return Rect.fromLTRB(
      sp.x(proj.minX) - margin - 1,
      sp.y(proj.minY) - margin - 1,
      sp.x(proj.maxX) + margin + 1,
      sp.y(proj.maxY) + margin + 1,
    );
  }

  static _Space? _current;

  /// Every uniform of one stamp (StampDiaryCalendarShaderStamp).
  static Rect _setStamp(
    ui.FragmentShader shader,
    StampProjection proj,
    _Space sp, {
    required double halfWidth,
    required double halfHeight,
    required double w,
    required double h,
    required double aa,
    required double dim,
    required int holes,
    required double artSide,
    double markWidth = 1,
    double markHeight = 1,
    double margin = 0,
    double shadow = 0,
    StampCurl? curl,
    double sheenPos = 0,
    double sheenAmt = 0,
    double inkWet = 0,
    double inkOn = 0,
    double inkSpread = 0,
    double inkThreshold = 1,
  }) {
    _current = sp;
    final rect = _setView(shader, proj, halfWidth, halfHeight, margin);
    final c = curl ?? (_flatCurl..flatten());
    // Cover fit of the art.
    double cx = 0, cy = 0, cw = artSide, ch = artSide;
    if (w < h) {
      cw = artSide * w / h;
      cx = (artSide - cw) / 2;
    } else {
      ch = artSide * h / w;
      cy = (artSide - ch) / 2;
    }
    final k = _P.outer / (_P.markRadius * w);
    var i = 16;
    shader
      ..setFloat(i++, w)
      ..setFloat(i++, h)
      ..setFloat(i++, aa)
      ..setFloat(i++, dim)
      ..setFloat(i++, cx)
      ..setFloat(i++, cy)
      ..setFloat(i++, cw)
      ..setFloat(i++, ch)
      ..setFloat(i++, 10)
      ..setFloat(i++, holes.toDouble())
      ..setFloat(i++, _T.perforationRadius)
      ..setFloat(i++, shadow)
      ..setFloat(i++, c.nx)
      ..setFloat(i++, c.ny)
      ..setFloat(i++, c.a)
      ..setFloat(i++, c.r)
      ..setFloat(i++, sheenPos)
      ..setFloat(i++, sheenAmt)
      ..setFloat(i++, inkWet)
      ..setFloat(i++, inkOn)
      ..setFloat(i++, _P.markX * w)
      ..setFloat(i++, _P.markY * h)
      ..setFloat(i++, k)
      ..setFloat(i++, _P.markRotation)
      ..setFloat(i++, inkSpread)
      ..setFloat(i++, inkThreshold)
      ..setFloat(i++, _P.ringX)
      ..setFloat(i++, _P.ringY)
      ..setFloat(i++, halfWidth)
      ..setFloat(i++, halfHeight)
      ..setFloat(i++, artSide)
      ..setFloat(i++, artSide)
      ..setFloat(i++, markWidth)
      ..setFloat(i++, markHeight)
      ..setFloat(i++, 0)
      ..setFloat(i, 0);
    return rect;
  }

  void _backdrop(Canvas canvas, Size size) {
    final sp = space;
    final s = sp.s, oy = sp.oy;
    canvas.drawRect(Offset.zero & size, _fill..color = _page);
    canvas.save();
    canvas.translate(0, oy);
    canvas.scale(s);
    final heroTop = -oy / s;
    canvas.drawRect(
      Rect.fromLTRB(0, heroTop, _T.refWidth, _T.heroBottom),
      _fill..shader = _heroGradient,
    );
    _fill.shader = null;
    _fill.color = _heroLine;
    final paperRows =
        ((_T.heroBottom - _T.paperPhaseY) / _T.paperPitch).floor() + 1;
    final paperCols = (_T.refWidth / _T.paperPitch).ceil() + 1;
    for (var i = 0; i < paperCols; i++) {
      final x = _T.paperPhaseX - _T.paperPitch + i * _T.paperPitch - .5;
      canvas.drawRect(
        Rect.fromLTWH(x, heroTop, 1, _T.heroBottom - heroTop),
        _fill,
      );
    }
    for (var i = 0; i < paperRows; i++) {
      final y = _T.paperPhaseY + i * _T.paperPitch - .5;
      canvas.drawRect(Rect.fromLTWH(0, y, _T.refWidth, 1), _fill);
    }
    final first = _M.firstWeekday(month), count = _M.daysIn(month);
    _fill.color = const Color(0xFF111111);
    for (var i = 0; i < _T.rows * 7; i++) {
      final day = i - first + 1;
      if (day >= 1 && day <= count) continue;
      canvas.drawRect(
        Rect.fromLTWH(
          (i % 7) * _T.columnWidth,
          _T.gridTop + (i ~/ 7) * _T.rowHeight,
          _T.columnWidth,
          _T.rowHeight,
        ),
        _fill,
      );
    }
    _fill.color = const Color(0xFF222222);
    const bottom = _T.gridTop + _T.rows * _T.rowHeight;
    for (var i = 0; i < 8; i++) {
      canvas.drawRect(
        Rect.fromLTWH(
          i * _T.columnWidth - _T.gridLine / 2,
          _T.weekdayTop,
          _T.gridLine,
          bottom - _T.weekdayTop,
        ),
        _fill,
      );
    }
    for (var i = 0; i < _T.rows + 2; i++) {
      final y = i == 0 ? _T.weekdayTop : _T.gridTop + (i - 1) * _T.rowHeight;
      canvas.drawRect(
        Rect.fromLTWH(0, y - _T.gridLine / 2, _T.refWidth, _T.gridLine),
        _fill,
      );
    }
    canvas.restore();
  }

  static final _heroGradient = ui.Gradient.linear(
    Offset.zero,
    const Offset(0, _T.heroBottom),
    const [Color(0xFF010101), Color(0xFF060606)],
  );

  TextStyle _dayStyle() => typeStyle(
    _T.daySize * space.s,
    const Color(0xFFFFFFFF),
    weight: FontWeight.w600,
    tabular: true,
  );

  void _centred(Canvas canvas, TextPainter t, Rect cell) =>
      t.paint(canvas, cell.center - Offset(t.width / 2, t.height / 2));

  Rect _cell(int day) => Rect.fromLTWH(
    _M.cellColumn(day, month) * _T.columnWidth * space.s,
    space.y(_T.gridTop + _M.cellRow(day, month) * _T.rowHeight),
    _T.columnWidth * space.s,
    _T.rowHeight * space.s,
  );

  /// Weekdays, the numbers of the days without a stamp, and the year and month.
  void _text(Canvas canvas) {
    final sp = space;
    final s = sp.s;
    final weekday = typeStyle(
      _T.weekdaySize * s,
      const Color(0xFF737373),
      weight: FontWeight.w600,
    );
    for (var i = 0; i < 7; i++) {
      _centred(
        canvas,
        textPainter(_T.weekdays[i], weekday),
        Rect.fromLTRB(
          i * _T.columnWidth * s,
          sp.y(_T.weekdayTop),
          (i + 1) * _T.columnWidth * s,
          sp.y(_T.gridTop),
        ),
      );
    }
    final may = _M.isMay2026(month);
    final style = _dayStyle();
    for (var day = 1; day <= _M.daysIn(month); day++) {
      if (may && _M.memoryIndex(day, month) >= 0) continue;
      _centred(canvas, textPainter('$day', style), _cell(day));
    }
    final right = sp.width - _T.titleInset * s;
    paintBaseline(
      canvas,
      textPainter(
        '${month.year}',
        typeStyle(
          _T.yearSize * s,
          const Color(0xFF9A9A9A),
          weight: FontWeight.w400,
        ),
      ),
      right,
      sp.y(_T.yearBaseline),
      anchor: 1,
    );
    paintBaseline(
      canvas,
      textPainter(
        _T.monthNames[month.month - 1],
        typeStyle(
          _T.monthSize * s,
          const Color(0xFFFFFFFF),
          weight: FontWeight.w700,
        ),
      ),
      right,
      sp.y(_T.monthBaseline),
      anchor: 1,
    );
  }

  /// The number of the emptied cell, with its ring, faded by the pose.
  void _reveal(Canvas canvas, StampPose pose) {
    if (pose.reveal <= 0) return;
    final day = StampData.memories[pose.memory].day;
    final cell = _cell(day);
    paintGroup(canvas, cell, pose.reveal, () {
      _centred(canvas, textPainter('$day', _dayStyle()), cell);
      _ring(canvas, day, 1);
    });
  }

  void _ring(Canvas canvas, int day, double alpha) {
    final s = space.s;
    final rect = _cell(
      day,
    ).deflate(_T.selectionInset * s).deflate(_T.selectionLine / 2);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect,
        Radius.circular(_T.selectionRadius * s - _T.selectionLine / 2),
      ),
      _stroke..color = rgb(0xFFFFFF, .72 * alpha),
    );
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.month != month ||
      old.dpr != dpr ||
      old.ready != ready ||
      old.space != space;
}

/// The shaders of one calendar and what does not change between frames: the collage baked into an
/// image (seven stamps, the two lowest soft) and the uniforms of the seven cell stamps.
class _Shaders {
  _Shaders() {
    final r = StampDiaryCalendarResources.stamp!;
    actor = r.fragmentShader();
    shadow = StampDiaryCalendarResources.shadow!.fragmentShader();
    for (var i = 0; i < StampData.memories.length; i++) {
      cells.add(
        r.fragmentShader()
          ..setImageSampler(
            0,
            StampDiaryCalendarResources.small[StampData.memories[i].art],
            filterQuality: FilterQuality.low,
          )
          ..setImageSampler(1, StampDiaryCalendarResources.blank!),
      );
      cellRects.add(Rect.zero);
    }
    for (final item in StampData.pile) {
      piles.add(
        r.fragmentShader()
          ..setImageSampler(
            0,
            StampDiaryCalendarResources.full[item.art],
            filterQuality: FilterQuality.low,
          )
          ..setImageSampler(1, StampDiaryCalendarResources.blank!),
      );
    }
  }

  late final ui.FragmentShader actor, shadow;
  final cells = <ui.FragmentShader>[], piles = <ui.FragmentShader>[];
  final cellRects = <Rect>[];
  ui.Image? pile;
  Rect pileRect = Rect.zero;
  int _actor = -1;
  double _w = -1, _h = -1, _s = -1, _oy = 0, _dpr = 0;
  static final _proj = StampProjection();

  void bindActor(int memory) {
    if (memory == _actor) return;
    _actor = memory;
    final mem = StampData.memories[memory];
    actor
      ..setImageSampler(
        0,
        StampDiaryCalendarResources.full[mem.art],
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        1,
        StampDiaryCalendarResources.postmarks[mem.day]!,
        filterQuality: FilterQuality.low,
      );
  }

  void layout(_Space sp, double dpr) {
    if (sp.width == _w &&
        sp.height == _h &&
        sp.s == _s &&
        sp.oy == _oy &&
        dpr == _dpr &&
        pile != null)
      return;
    _w = sp.width;
    _h = sp.height;
    _s = sp.s;
    _oy = sp.oy;
    _dpr = dpr;
    final aa = .7 / (3 * sp.s);
    for (var i = 0; i < StampData.memories.length; i++) {
      final mem = StampData.memories[i];
      _proj.set(
        cx: _M.cellX(mem.day, _M.may2026),
        cy: _M.cellY(mem.day, _M.may2026),
      );
      cellRects[i] = _StampPainter._setStamp(
        cells[i],
        _proj,
        sp,
        halfWidth: mem.w / 2 + 2,
        halfHeight: mem.h / 2 + 2,
        w: mem.w,
        h: mem.h,
        aa: aa,
        dim: 1,
        holes: _M.holesDown(_M.landingQuad(i)),
        artSide: 192,
      );
    }
    _bakePile(sp, aa);
  }

  void _bakePile(_Space sp, double aa) {
    pile?.dispose();
    final k = math.min(dpr3(_dpr), 3.0);
    pileRect = Rect.fromLTRB(-8, -8, sp.width + 8, sp.y(_T.heroBottom));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(k)
      ..translate(-pileRect.left, -pileRect.top);
    canvas.clipRect(
      Rect.fromLTWH(
        sp.x(-60),
        sp.y(-120),
        sp.x(_T.refWidth + 120),
        (_T.heroBottom + 120) * sp.s,
      ),
    );
    final paint = Paint();
    final full = Offset.zero & Size(sp.width, sp.height);
    for (var i = 0; i < StampData.pile.length; i++) {
      final item = StampData.pile[i];
      final q = item.quad;
      final shader = piles[i];
      void stamp(double blur) {
        _proj.quad(q);
        final rect = _StampPainter._setStamp(
          shader,
          _proj,
          sp,
          halfWidth: q.w / 2 + 2,
          halfHeight: q.h / 2 + 2,
          w: q.w,
          h: q.h,
          aa: aa,
          dim: 1,
          holes: _M.holesDown(q),
          artSide: 420,
          margin: blur * sp.s * 3.2,
        );
        if (blur > 0) {
          canvas.saveLayer(
            rect,
            Paint()
              ..imageFilter = ui.ImageFilter.blur(
                sigmaX: blur * sp.s,
                sigmaY: blur * sp.s,
                tileMode: TileMode.decal,
              ),
          );
        }
        canvas.drawRect(rect, paint..shader = shader);
        if (blur > 0) canvas.restore();
      }

      if (item.blurBottom <= 0) {
        stamp(0);
        continue;
      }
      // Depth of field: soft at the top, softer towards the bottom of the hero.
      stamp(item.blurTop);
      final top = sp.y(q.y + q.h * item.soft);
      canvas.saveLayer(full, Paint());
      stamp(item.blurBottom);
      canvas.drawRect(
        full,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = ui.Gradient.linear(
            Offset(0, top),
            Offset(0, top + 50 * sp.s),
            const [Color(0x00000000), Color(0xFF000000)],
          ),
      );
      canvas.restore();
    }
    pile = recorder.endRecording().toImageSync(
      (pileRect.width * k).ceil(),
      (pileRect.height * k).ceil(),
    );
  }

  static double dpr3(double dpr) => dpr <= 0 ? 3 : dpr;
}
