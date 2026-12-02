import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'layout.dart';
import 'motion.dart';

typedef _M = GhostCompleteFieldMotion;
typedef _L = GhostCompleteFieldLayout;
typedef _Tw = GhostCompleteFieldTween;

abstract final class _C {
  static final page = rgb(0xFBFBFC);
  static final ink = rgb(0x0E121A);
  static final hint = rgb(0xA3A9B6);
  static final accent = rgb(0xD9472B);
  static final front = rgb(0xE0714F);
  static final muted = rgb(0x8A90A0);
  static final hairline = rgb(0xE6E7EB);
  static final body2 = rgb(0x5B6170);
  static const shade = 0x151A24;
  static const transparent = Color(0x00000000);
}

/// Layout of the screen (pt).
class GhostCompleteFieldGeo {
  GhostCompleteFieldGeo(this.W, this.H, double top, double bottom) {
    final compact = H < 740;
    margin = math.max(20, (W - 440) / 2);
    width = W - margin * 2;
    navTop = top + (compact ? 2 : 6);
    rowH = compact ? 42 : 46;
    rowsTop = navTop + 44 + (compact ? 2 : 8);
    ccTop = rowsTop + rowH;
    ccX = margin + labelW;
    ccWidth = width - labelW;
    bodyTop = rowsTop + rowH * 3 + (compact ? 12 : 16);
    bodyH = line * (compact ? 4 : 6);
    toolbarTop = H - bottom - 50;
    quoteTop = bodyTop + bodyH + (compact ? 8 : 14);
    quoteH = math.max(0, toolbarTop - 12 - quoteTop);
    subjectX =
        textPainter('Subject:', typeStyle(15, _C.muted)).width.ceilToDouble() +
        8;
    _key = (W, H, top, bottom);
  }

  static const line = 26.0;
  static const rowLine = 22.0;
  static const labelW = 36.0;
  static const chipsLeft = 12.0;

  final double W, H;
  late final double margin,
      width,
      navTop,
      rowH,
      rowsTop,
      ccTop,
      ccX,
      ccWidth,
      bodyTop,
      bodyH,
      toolbarTop;
  late final double quoteTop, quoteH, subjectX;
  late final (double, double, double, double) _key;

  bool same(double w, double h, double top, double bottom) =>
      _key == (w, h, top, bottom);
}

/// A reply in Postbox, a mail app that finishes your sentences. The loop types without focusing
/// anything (no keyboard). In Cc it types "theo@", two domain chips pop beside the caret and the
/// tapped one stretches into the field. In the body it types "Hi Mara, tha": the rest of the
/// phrase appears behind the caret in grey, word by word out of a blur, and a tap on the keycap
/// fills it with ink while the caret jumps to its end. A few more letters, a second suggestion,
/// and a swipe to the right accepts it. Then the reply clears.
class GhostCompleteField extends StatefulWidget {
  const GhostCompleteField({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo [GhostCompleteFieldMotion.loop]).
  final double? previewTime;

  static const loop = GhostCompleteFieldMotion.loop;

  @override
  State<GhostCompleteField> createState() => GhostCompleteFieldState();
}

class GhostCompleteFieldState extends State<GhostCompleteField>
    with SingleTickerProviderStateMixin, EngineClock {
  static const subject = 'Re: Tuesday notes';
  static final ccStyle = typeStyle(17, _C.ink);
  static final bodyStyle = typeStyle(18, _C.ink);
  static final chipStyle = typeStyle(
    13.5,
    rgb(0xB43A22),
    weight: FontWeight.w500,
  );
  static final subjectStyle = typeStyle(
    17,
    _C.ink,
    weight: FontWeight.w600,
    kerning: -.2,
  );

  static double chipWidth(String label) =>
      _L.textWidth(chipStyle, label).ceilToDouble() + 20;

  final _frame = ValueNotifier(0);
  GhostCompleteFieldGeo? geo;
  GhostCompleteFieldController? body, cc;
  final bodyText = TextEditingController(), ccText = TextEditingController();
  final subjectText = TextEditingController(text: subject);
  final bodyFocus = FocusNode(),
      ccFocus = FocusNode(),
      subjectFocus = FocusNode();

  /// 0 = the loop (or rest), 1 = a person drives, 2 = clearing before the loop restarts.
  int mode = 0;
  List<String> chips = _M.ccChips;
  _L _bodyAuto = _L.empty, _ccAuto = _L.empty;
  double _autoStretch = 80;
  final _uShow = _Tw(), _uTake = _Tw(), _uStretch = _Tw(80), _uSend = _Tw();
  int _uPick = -1;
  bool _picking = false;
  int _chipCount = _M.ccChips.length;
  double _lastTouch = 0, _returnAt = 0, _loopStart = 0;
  double? _pickDoneAt, _sendIdleAt;

  final bodyPose = GhostCompleteFieldPose(), ccPose = GhostCompleteFieldPose();
  final chipsPose = GhostCompleteFieldChipsPose();
  final dotPose = GhostCompleteFieldDotPose();
  double send = 0;

  bool get auto => widget.autoPlay && !reducedMotion;
  bool get still => widget.autoPlay && reducedMotion;
  bool get _focused =>
      bodyFocus.hasFocus || ccFocus.hasFocus || subjectFocus.hasFocus;

  _L get bodyLayout => mode == 0 ? _bodyAuto : body!.layout;
  _L get ccLayout => mode == 0 ? _ccAuto : cc!.layout;

  @override
  void initState() {
    super.initState();
    for (final f in [bodyFocus, ccFocus, subjectFocus]) {
      f.addListener(_focusChanged);
    }
    bodyText.addListener(() => body?.textChanged(bodyText.text));
    ccText.addListener(() => cc?.textChanged(ccText.text));
    String lastSubject = subject;
    subjectText.addListener(() {
      if (subjectText.text != lastSubject) {
        lastSubject = subjectText.text;
        _touch();
      }
    });
  }

  @override
  void dispose() {
    for (final d in [bodyText, ccText, subjectText]) {
      d.dispose();
    }
    for (final f in [bodyFocus, ccFocus, subjectFocus]) {
      f.dispose();
    }
    _frame.dispose();
    super.dispose();
  }

  void _configure(GhostCompleteFieldGeo g) {
    geo = g;
    _bodyAuto = _L(
      bodyStyle,
      _M.bodyFull,
      _M.bodyGhosts,
      g.width,
      GhostCompleteFieldGeo.line,
    );
    _ccAuto = _L(
      ccStyle,
      _M.ccFull,
      _M.ccGhosts,
      g.ccWidth,
      GhostCompleteFieldGeo.rowLine,
    );
    _autoStretch = _L.textWidth(ccStyle, _M.ccDomain) + 8;
    if (body != null) return;
    final b = GhostCompleteFieldController(
      style: bodyStyle,
      width: g.width,
      lineHeight: GhostCompleteFieldGeo.line,
      multiline: true,
      suggests: true,
      clock: () => now,
    );
    final c = GhostCompleteFieldController(
      style: ccStyle,
      width: g.ccWidth,
      lineHeight: GhostCompleteFieldGeo.rowLine,
      multiline: false,
      suggests: false,
      clock: () => now,
    );
    b
      ..still = reducedMotion
      ..onChange = _onBodyChange
      ..write = (t) => _write(bodyText, t);
    c
      ..still = reducedMotion
      ..onChange = _onCcChange
      ..write = (t) => _write(ccText, t);
    body = b;
    cc = c;
    _loopStart = now;
  }

  void _write(TextEditingController controller, String text) {
    if (controller.text == text) return;
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  @override
  void onReducedMotion(bool reduced) {
    body?.still = reduced;
    cc?.still = reduced;
    _frame.value++;
  }

  @override
  void didUpdateWidget(GhostCompleteField oldWidget) {
    super.didUpdateWidget(oldWidget);
    _frame.value++;
    wake();
  }

  double loopTime(double now) {
    final p = widget.previewTime;
    if (p != null) return p % _M.loop;
    if (still) return _M.tFilled;
    if (!auto) return 0;
    final e = now - _loopStart;
    return e <= 0 ? 0 : e % _M.loop;
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (auto || mode != 0 || _pickDoneAt != null || _sendIdleAt != null);

  @override
  void onTick(double now, double dt) {
    body?.tick(now);
    cc?.tick(now);
    final pick = _pickDoneAt;
    if (pick != null && now >= pick) {
      _pickDoneAt = null;
      _picking = false;
      _chipCount = 0;
      chips = const [];
      _uShow.set(0);
      _uPick = -1;
      _uTake.set(0);
    }
    final sendAt = _sendIdleAt;
    if (sendAt != null && now >= sendAt) {
      _sendIdleAt = null;
      _lastTouch = now - _M.idle;
    }
    if (mode != 0) _watch(now);
    _frame.value++;
  }

  /// The poses for [now], written into the reused pose objects.
  void _poses(double now) {
    final t = loopTime(now);
    if (mode != 0) {
      body!.pose(now, bodyPose);
      cc!.pose(now, ccPose);
      chipsPose
        ..show = _uShow.value(now)
        ..pick = _uPick
        ..take = _uTake.value(now);
      send = _uSend.value(now);
      dotPose
        ..alpha = 0
        ..travel = 0
        ..scale = 1;
      return;
    }
    _M.autoBody(t, bodyPose);
    _M.autoCc(t, ccPose);
    if (still) {
      bodyPose.caret = 0;
      ccPose.caret = 0;
    }
    final looping = auto || widget.previewTime != null;
    if (looping) {
      _M.autoChips(t, chipsPose);
      _M.autoDot(t, dotPose);
    } else {
      chipsPose
        ..show = 0
        ..pick = -1
        ..take = 0;
      dotPose
        ..alpha = 0
        ..scale = 1
        ..travel = 0;
    }
    send = _M.autoSend(t);
  }

  double get stretch => mode == 0 ? _autoStretch : _uStretch.value(now);

  List<Offset> fingerTargets(GhostCompleteFieldGeo g) {
    const line = GhostCompleteFieldGeo.line;
    final runs = _bodyAuto.runs;
    final r0 = runs.isEmpty ? null : runs.first;
    final r1 = runs.length > 1 ? runs[1] : null;
    const typedStop = _M.ccTyped.length;
    final typedX = _ccAuto.cx.length > typedStop ? _ccAuto.cx[typedStop] : 0.0;
    final swipeY = r1 == null ? 0.0 : _bodyAuto.cy[r1.end];
    return [
      Offset(g.ccX + 48, g.ccTop + g.rowH / 2),
      Offset(
        g.ccX + typedX + GhostCompleteFieldGeo.chipsLeft + 44,
        g.ccTop + g.rowH / 2,
      ),
      Offset(g.margin + 72, g.bodyTop + line / 2),
      Offset(
        g.margin + (r0?.chipX ?? 0) + _L.keycapW / 2,
        g.bodyTop + (r0?.chipY ?? 0) + line / 2,
      ),
      Offset(g.margin + g.width * .2, g.bodyTop + swipeY + line / 2),
    ];
  }

  // MARK: events

  void _onBodyChange(String text) =>
      _uSend.to(text.trim().isEmpty ? 0 : 1, .22, now: now);

  void _onCcChange(String text) {
    if (_picking) return;
    final next = _L.suggestDomains(text);
    if (next.isNotEmpty && _chipCount == 0) {
      _uShow
        ..set(0)
        ..to(2, 2, now: now);
    }
    if (next.isEmpty) _uShow.set(0);
    _chipCount = next.length;
    chips = next;
  }

  void _touch() => _lastTouch = now;

  /// Hands the loop's current text to the person, so taking over never jumps.
  void enterUser() {
    _touch();
    if (mode == 1) return;
    if (mode == 0) {
      final t = still ? _M.tFilled : (auto ? loopTime(now) : 0.0);
      final address = _M.ccFull.substring(0, _M.ccCount(t));
      final message = _M.bodyFull.substring(0, _M.bodyCount(t));
      cc!.adopt(address, thenSuggest: false);
      body!.adopt(message);
      final next = _L.suggestDomains(address);
      _chipCount = next.length;
      chips = next;
      _uShow.set(next.isEmpty ? 0 : 2);
      _uPick = -1;
      _uTake.set(0);
      _uSend.set(message.isEmpty ? 0 : 1);
    } else {
      body!.ink.to(1, .15, now: now);
      cc!.ink.to(1, .15, now: now);
    }
    mode = 1;
    _frame.value++;
    wake();
  }

  void _focusChanged() {
    if (body == null) return;
    if (bodyFocus.hasFocus || ccFocus.hasFocus || subjectFocus.hasFocus) {
      enterUser();
    } else {
      _touch();
    }
    if (bodyFocus.hasFocus) {
      body!.didFocus();
    } else {
      body!.didBlur();
    }
    if (ccFocus.hasFocus) {
      cc!.didFocus();
    } else {
      cc!.didBlur();
    }
    _frame.value++;
    wake();
  }

  void _watch(double now) {
    if (mode == 1) {
      if (!_focused && now - _lastTouch > _M.idle) {
        mode = 2;
        _returnAt = now;
        final d = reducedMotion ? 0.0 : _M.returnLen * .6;
        body!.ink.to(0, d, now: now);
        cc!.ink.to(0, d, now: now);
        _uSend.to(0, d, now: now);
        _uShow.set(0);
      }
      return;
    }
    if (now - _returnAt > _M.returnLen) {
      _uPick = -1;
      _uTake.set(0);
      body!.adopt('', thenSuggest: false);
      cc!.adopt('', thenSuggest: false);
      _write(subjectText, subject);
      _picking = false;
      _pickDoneAt = null;
      _chipCount = _M.ccChips.length;
      chips = _M.ccChips;
      _loopStart = now;
      mode = 0;
    }
  }

  /// A domain chip was tapped: it stretches into the field and its text takes ink there.
  void pick(int index) {
    enterUser();
    final c = cc!;
    final address = c.typed;
    final parts = address.split('@');
    final options = _L.suggestDomains(address);
    if (parts.length != 2 || index >= options.length || _picking) return;
    final label = options[index];
    final rest = label.substring(parts[1].length);
    if (rest.isEmpty) return;
    _picking = true;
    _uStretch.set(_L.textWidth(ccStyle, rest) + 8);
    c
      ..offer(rest, quiet: true)
      ..accept(fresh: true);
    _uPick = index;
    _uTake
      ..set(0)
      ..to(1, reducedMotion ? 0 : _M.pickS, now: now);
    _pickDoneAt = now + (reducedMotion ? 0 : _M.pickS) + .06;
    wake();
  }

  void onSend() {
    enterUser();
    dismissKeyboard();
    HapticFeedback.lightImpact();
    _sendIdleAt = now + .12;
    wake();
  }

  void dismissKeyboard() {
    for (final f in [bodyFocus, ccFocus, subjectFocus]) {
      f.unfocus();
    }
  }

  // MARK: body swipe

  bool _panning = false;
  double _panDx = 0;

  void _panStart(DragStartDetails d) {
    _panning = false;
    _panDx = 0;
  }

  void _panUpdate(DragUpdateDetails d) {
    _panDx += d.delta.dx;
    if (!_panning) {
      if (_panDx <= 0) return;
      _panning = true;
      enterUser();
      body!.panBegan();
    }
    body!.panChanged(_panDx);
    _frame.value++;
  }

  void _panEnd(DragEndDetails d) {
    if (!_panning) return;
    _panning = false;
    body!.panEnded(velocity: d.velocity.pixelsPerSecond.dx, cancelled: false);
    _frame.value++;
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.paddingOf(context);
    return ColoredBox(
      color: _C.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          var g = geo;
          if (g == null ||
              !g.same(size.width, size.height, insets.top, insets.bottom)) {
            g = GhostCompleteFieldGeo(
              size.width,
              size.height,
              insets.top,
              insets.bottom,
            );
            _configure(g);
          }
          return ClipRect(
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: dismissKeyboard,
                  ),
                ),
                ..._static(g),
                Positioned.fill(
                  child: IgnorePointer(
                    child: RepaintBoundary(
                      child: CustomPaint(painter: _Live(this, _frame)),
                    ),
                  ),
                ),
                ..._inputs(g),
                Positioned.fill(
                  child: ListenableBuilder(
                    listenable: _frame,
                    builder: (context, _) => _hits(g!),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // MARK: inputs

  Widget _editable(
    TextEditingController controller,
    FocusNode focus,
    TextStyle style, {
    bool visible = false,
    int? maxLines = 1,
    int maxLength = 36,
    TextInputType? keyboard,
    String? label,
  }) => Semantics(
    label: label,
    textField: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focus.requestFocus,
      child: EditableText(
        controller: controller,
        focusNode: focus,
        maxLines: maxLines,
        style: visible ? style : style.copyWith(color: _C.transparent),
        cursorColor: visible ? _C.accent : _C.transparent,
        backgroundCursorColor: _C.muted,
        autocorrect: false,
        enableSuggestions: false,
        keyboardType:
            keyboard ??
            (maxLines == 1 ? TextInputType.text : TextInputType.multiline),
        textInputAction: maxLines == 1
            ? TextInputAction.next
            : TextInputAction.newline,
        inputFormatters: [LengthLimitingTextInputFormatter(maxLength)],
        onSubmitted: (_) => focus.unfocus(),
      ),
    ),
  );

  List<Widget> _inputs(GhostCompleteFieldGeo g) => [
    Positioned(
      left: g.ccX,
      top: g.ccTop + (g.rowH - GhostCompleteFieldGeo.rowLine) / 2,
      width: g.ccWidth,
      height: GhostCompleteFieldGeo.rowLine,
      child: _editable(
        ccText,
        ccFocus,
        ccStyle,
        keyboard: TextInputType.emailAddress,
        label: 'Add people',
      ),
    ),
    Positioned(
      left: g.margin + g.subjectX,
      top: g.rowsTop + g.rowH * 2,
      width: g.width - g.subjectX,
      height: g.rowH,
      child: Align(
        alignment: Alignment.centerLeft,
        child: _editable(
          subjectText,
          subjectFocus,
          subjectStyle,
          visible: true,
          maxLength: 200,
          label: 'Subject',
        ),
      ),
    ),
    Positioned(
      left: g.margin,
      top: g.bodyTop,
      width: g.width,
      height: g.bodyH,
      child: GestureDetector(
        onHorizontalDragStart: _panStart,
        onHorizontalDragUpdate: _panUpdate,
        onHorizontalDragEnd: _panEnd,
        child: _editable(
          bodyText,
          bodyFocus,
          bodyStyle,
          maxLines: null,
          maxLength: 220,
          label: 'Write your reply',
        ),
      ),
    ),
  ];

  // MARK: hit areas that follow the poses

  Widget _hits(GhostCompleteFieldGeo g) {
    if (body == null) return const SizedBox.shrink();
    _poses(now);
    final children = <Widget>[
      Positioned(
        left: g.margin + g.width - 32 - 10,
        top: g.navTop + 6 - 10,
        width: 52,
        height: 52,
        child: Semantics(
          button: true,
          label: 'Send',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onSend,
          ),
        ),
      ),
    ];
    final p = bodyPose, l = bodyLayout;
    if (p.run >= 0 && p.run < l.runs.length && p.keycap > .01) {
      final run = l.runs[p.run];
      children.add(
        Positioned(
          left: g.margin + run.chipX - 8,
          top:
              g.bodyTop + run.chipY + (GhostCompleteFieldGeo.line - 26) / 2 - 8,
          width: _L.keycapW + 16,
          height: 28 + 16,
          child: Semantics(
            button: true,
            label: 'Accept suggestion',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => body!.press(true),
              onTapUp: (_) => body!.press(false),
              onTapCancel: () => body!.press(false),
              onTap: () {
                enterUser();
                body!.accept();
                wake();
              },
            ),
          ),
        ),
      );
    }
    if (chipsPose.show > 0) {
      final origin = _chipOrigin(g);
      var x = 0.0;
      for (var i = 0; i < chips.length; i++) {
        final w = chipWidth(chips[i]);
        children.add(
          Positioned(
            left: origin.dx + x - 6,
            top: origin.dy - 6,
            width: w + 12,
            height: 26 + 12,
            child: Semantics(
              button: true,
              label: 'Use ${chips[i]}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => pick(i),
              ),
            ),
          ),
        );
        x += w + 8;
      }
    }
    return Stack(children: children);
  }

  Offset _chipOrigin(GhostCompleteFieldGeo g) {
    final l = ccLayout, p = ccPose;
    final stop = (p.run >= 0 && p.run < l.runs.length)
        ? l.runs[p.run].start
        : p.n;
    final caret = l.cx[math.min(l.cx.length - 1, math.max(0, stop))];
    return Offset(
      g.ccX + caret + GhostCompleteFieldGeo.chipsLeft,
      g.ccTop + (g.rowH - 26) / 2,
    );
  }

  // MARK: everything that never moves

  List<Widget> _static(GhostCompleteFieldGeo g) {
    Widget row(double top, List<Widget> content) => Positioned(
      left: g.margin,
      top: top,
      width: g.width,
      height: g.rowH,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: _C.hairline, width: 1 / 3),
          ),
        ),
        child: Row(children: content),
      ),
    );
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Text(text, style: typeStyle(15, _C.muted)),
    );
    return [
      Positioned(
        left: g.margin,
        top: g.navTop,
        height: 44,
        child: Center(child: Text('Cancel', style: typeStyle(17, _C.accent))),
      ),
      Positioned(
        left: 0,
        top: g.navTop,
        width: g.W,
        height: 44,
        child: Center(
          child: Text(
            'Reply',
            style: typeStyle(17, _C.ink, weight: FontWeight.w600, kerning: -.2),
          ),
        ),
      ),
      row(g.rowsTop, [label('To:'), _token()]),
      row(g.ccTop, [label('Cc:')]),
      row(g.rowsTop + g.rowH * 2, [label('Subject:')]),
      Positioned(
        left: g.margin,
        top: g.quoteTop,
        width: g.width,
        height: g.quoteH,
        child: IgnorePointer(
          child: ClipRect(
            child: Stack(
              children: [
                Positioned(left: 0, right: 0, top: 0, child: _quote()),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 44,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [_C.page.withValues(alpha: 0), _C.page],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      Positioned(
        left: g.margin,
        top: g.toolbarTop,
        width: g.width,
        height: 50,
        child: IgnorePointer(child: _toolbar()),
      ),
    ];
  }

  Widget _token() => Container(
    height: 28,
    padding: const EdgeInsets.only(left: 4, right: 10),
    decoration: ShapeDecoration(
      color: rgb(0xEEF0F4),
      shape: const StadiumBorder(),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 20,
          height: 20,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: rgb(0x3E4A63),
            shape: BoxShape.circle,
          ),
          child: Text(
            'MO',
            style: typeStyle(9, rgb(0xF4F5F8), weight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'Mara Okafor',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: typeStyle(15, _C.ink, weight: FontWeight.w500),
          ),
        ),
      ],
    ),
  );

  Widget _quote() {
    final line = typeStyle(15, _C.body2, lineHeight: 21);
    Widget q(String text) => Text(text, style: line);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 18,
          child: Text(
            'On Tue 12 May at 16:42, Mara Okafor wrote:',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: typeStyle(13, _C.muted),
          ),
        ),
        const SizedBox(height: 8),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                decoration: BoxDecoration(
                  color: rgb(0xE1E4EA),
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _file(),
                      const SizedBox(height: 7),
                      for (final (i, t) in const [
                        'Hi Ines,',
                        "Notes from today's walkthrough are attached. Three things to settle before Friday:",
                        '1. Move the launch review to Thursday',
                        '2. Pick one of the two onboarding flows',
                        '3. Decide who owns the pricing page',
                        'Shout if I missed anything.',
                        'Mara',
                      ].indexed) ...[
                        if (i > 0) const SizedBox(height: 7),
                        q(t),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _file() => Padding(
    padding: const EdgeInsets.only(bottom: 4),
    child: Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _C.hairline, width: 1 / 3),
        boxShadow: [
          BoxShadow(
            color: rgb(_C.shade, .05),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: rgb(_C.shade, .05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          const CustomPaint(size: Size(30, 36), painter: _FileIcon()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tuesday notes.pdf',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: typeStyle(
                    15,
                    _C.ink,
                    weight: FontWeight.w600,
                    kerning: -.1,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '3 pages · 240 KB',
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.clip,
                  style: typeStyle(13, _C.muted, tabular: true),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _toolbar() => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        top: BorderSide(color: _C.hairline, width: 1 / 3),
      ),
    ),
    child: Row(
      children: [
        const CustomPaint(size: Size(20, 20), painter: _ToolIcon(0)),
        const SizedBox(width: 24),
        const CustomPaint(size: Size(20, 20), painter: _ToolIcon(1)),
        const SizedBox(width: 24),
        SizedBox(
          width: 20,
          height: 20,
          child: Center(
            child: Text(
              'Aa',
              style: typeStyle(13, _C.muted, weight: FontWeight.w500),
            ),
          ),
        ),
        Expanded(
          child: Text(
            'Swipe right or tap Tab to accept',
            textAlign: TextAlign.right,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: typeStyle(13, _C.muted),
          ),
        ),
      ],
    ),
  );
}

class _FileIcon extends CustomPainter {
  const _FileIcon();

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6)),
        Paint()..color = rgb(0xFCE9E3),
      )
      ..drawRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTWH(20, 0, 10, 10),
          bottomLeft: const Radius.circular(4),
          topRight: const Radius.circular(6),
        ),
        Paint()..color = rgb(0xF3C9BC),
      );
    final bar = Paint()..color = _C.accent.withValues(alpha: .55);
    var y = 13.0;
    for (final w in const [14.0, 18.0, 10.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(6, y, w, 2),
          const Radius.circular(1),
        ),
        bar,
      );
      y += 5;
    }
  }

  @override
  bool shouldRepaint(_FileIcon oldDelegate) => false;
}

/// SF Symbols "paperclip" and "photo", drawn as outlines.
class _ToolIcon extends CustomPainter {
  const _ToolIcon(this.kind);
  final int kind;

  static final _clip = Path()
    ..moveTo(15.2, 9.4)
    ..lineTo(9.6, 15)
    ..cubicTo(8.2, 16.4, 5.9, 16.4, 4.5, 15)
    ..cubicTo(3.1, 13.6, 3.1, 11.3, 4.5, 9.9)
    ..lineTo(10.6, 3.8)
    ..cubicTo(11.6, 2.8, 13.2, 2.8, 14.2, 3.8)
    ..cubicTo(15.2, 4.8, 15.2, 6.4, 14.2, 7.4)
    ..lineTo(8.3, 13.3)
    ..cubicTo(7.8, 13.8, 7, 13.8, 6.5, 13.3)
    ..cubicTo(6, 12.8, 6, 12, 6.5, 11.5)
    ..lineTo(11.6, 6.4);
  static final _photo = Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(2.5, 4, 15, 12),
        const Radius.circular(2.4),
      ),
    )
    ..addOval(Rect.fromCircle(center: const Offset(7.2, 8.3), radius: 1.4))
    ..moveTo(3, 14.6)
    ..lineTo(7.2, 11)
    ..lineTo(10.2, 13.6)
    ..moveTo(9.4, 12.9)
    ..lineTo(12.6, 10.2)
    ..lineTo(17, 14);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    kind == 0 ? _clip : _photo,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = _C.muted,
  );

  @override
  bool shouldRepaint(_ToolIcon oldDelegate) => false;
}

/// Everything that moves: the two drawn fields, the keycap, the chips, the send button and the
/// demo's finger.
class _Live extends CustomPainter {
  _Live(this.s, Listenable repaint) : super(repaint: repaint);
  final GhostCompleteFieldState s;

  static const _pad = 10.0;
  final _layer = Paint();
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _srcIn = Paint()..blendMode = BlendMode.srcIn;
  static final _bodyGhost = ui.Gradient.linear(
    Offset.zero,
    const Offset(1, 0),
    [_C.ink, _C.accent, _C.front, rgb(0xB7BCC8)],
    const [0, .3, .72, 1],
  );
  static final _ccGhost = ui.Gradient.linear(
    Offset.zero,
    const Offset(1, 0),
    [_C.ink, _C.accent, _C.front, rgb(0xD9472B, 0)],
    const [0, .3, .72, 1],
  );
  static final _ccHint = GhostCompleteFieldState.ccStyle.copyWith(
    color: _C.hint,
  );
  static final _bodyHint = GhostCompleteFieldState.bodyStyle.copyWith(
    color: _C.hint,
  );
  static final _rim = ui.Gradient.linear(
    const Offset(0, -16),
    const Offset(0, -16 + 32 * .12),
    const [Color(0x40FFFFFF), Color(0x00FFFFFF)],
  );
  static final _arrow = Path()
    ..moveTo(16, 22)
    ..lineTo(16, 10.5)
    ..moveTo(11, 15.3)
    ..lineTo(16, 10.3)
    ..lineTo(21, 15.3);

  void _group(Canvas c, double opacity, void Function() draw) {
    if (opacity <= .001) return;
    if (opacity >= .999) {
      draw();
      return;
    }
    c.saveLayer(null, _layer..color = Color.fromRGBO(255, 255, 255, opacity));
    draw();
    c.restore();
  }

  void _field(
    Canvas c,
    Offset at,
    GhostCompleteFieldPose p,
    _L l,
    TextStyle style,
    double width,
    double height,
    double lineHeight,
    String placeholder,
    TextStyle hintStyle,
    ui.Gradient ghost,
  ) {
    c
      ..save()
      ..translate(at.dx, at.dy);
    final box = Rect.fromLTWH(
      -_pad,
      -_pad,
      width + 2 * _pad,
      height + 2 * _pad,
    );
    if (p.hint > .001) {
      final ph = textPainter(
        placeholder,
        style.copyWith(color: _C.hint),
        maxLines: 1,
      );
      _group(
        c,
        p.hint,
        () => ph.paint(c, Offset(0, (lineHeight - ph.height) / 2)),
      );
    }
    _group(c, p.ink, () {
      if (p.n > 0) l.paintRange(c, 0, p.n);
      if (p.run >= 0 && p.run < l.runs.length) {
        final run = l.runs[p.run];
        for (var slot = 0; slot < run.words.length; slot++) {
          final word = run.words[slot];
          final arrived = _M.easeOutCubic(
            _M.clamp01((p.appear - slot * _M.wordGap) / _M.wordS),
          );
          final opacity = arrived * p.fade;
          if (opacity <= .001) continue;
          final a = math.max(word.a, p.n);
          if (a >= word.b) continue;
          final blur =
              _M.wordBlur * (1 - arrived) + _M.dissolveBlur * (1 - p.fade);
          final front =
              word.x0 + p.sweep * (run.length + _M.sweepBand) - word.off;
          _layer
            ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0))
            ..imageFilter = blur > .05
                ? ui.ImageFilter.blur(
                    sigmaX: blur,
                    sigmaY: blur,
                    tileMode: TileMode.decal,
                  )
                : null;
          c.saveLayer(box, _layer);
          _layer.imageFilter = null;
          l.paintRange(c, a, word.b);
          // The ink-to-grey ramp ends at the sweep's front.
          final x0 = front - _M.sweepBand;
          c
            ..save()
            ..translate(x0, 0)
            ..scale(_M.sweepBand, 1)
            ..drawRect(
              Rect.fromLTRB(
                (box.left - x0) / _M.sweepBand,
                box.top,
                (box.right - x0) / _M.sweepBand,
                box.bottom,
              ),
              _srcIn..shader = ghost,
            )
            ..restore()
            ..restore();
        }
      }
    });
    final caret = p.caret * p.ink;
    if (caret > .001) {
      final m = _L.metricsOf(style);
      final caretH = math.min(lineHeight, m.$1 + m.$2 + 2);
      final last = l.cx.length - 1;
      final from = math.min(last, math.max(0, p.caretFrom));
      final to = math.min(last, math.max(0, p.caretTo));
      final x = l.cx[from] + (l.cx[to] - l.cx[from]) * p.caretMix - 1;
      final y =
          l.cy[from] +
          (l.cy[to] - l.cy[from]) * _M.clamp01(p.caretMix) +
          (lineHeight - caretH) / 2;
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 2, caretH),
          const Radius.circular(1),
        ),
        _fill..color = _C.accent.withValues(alpha: caret.clamp(0.0, 1.0)),
      );
    }
    c.restore();
  }

  void _keycap(
    Canvas c,
    GhostCompleteFieldGeo g,
    GhostCompleteFieldPose p,
    _L l,
  ) {
    if (!(p.run >= 0 && p.run < l.runs.length && p.keycap > .01)) return;
    final run = l.runs[p.run];
    const w = _L.keycapW;
    final ox = g.margin + run.chipX,
        oy = g.bodyTop + run.chipY + (GhostCompleteFieldGeo.line - 26) / 2;
    final opacity = _M.clamp01(p.keycap * 2) * p.fade * p.ink;
    final scale = .7 + .3 * p.keycap;
    _group(c, opacity, () {
      c
        ..save()
        ..translate(ox + w / 2, oy + 14)
        ..scale(scale)
        ..translate(-w / 2, -14);
      final slab = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 2, w, 26),
        const Radius.circular(8),
      );
      final slabAlpha = 1 - .7 * p.keycapPress;
      c
        ..drawRRect(
          slab.shift(const Offset(0, 4)),
          _fill
            ..color = rgb(_C.shade, .12 * slabAlpha)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        )
        ..drawRRect(
          slab,
          _fill
            ..maskFilter = null
            ..color = rgb(0xC9CDD6, slabAlpha),
        );
      final face = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 1.5 * p.keycapPress, w, 26),
        const Radius.circular(8),
      );
      c
        ..drawRRect(face, _fill..color = const Color(0xFFFFFFFF))
        ..drawRRect(
          face.deflate(1 / 6),
          _stroke
            ..strokeWidth = 1 / 3
            ..color = rgb(0xD5D8DF),
        );
      final tab = textPainter(
        'Tab',
        typeStyle(14, _C.body2, weight: FontWeight.w600, kerning: .1),
      );
      final arrow = textPainter(
        '→',
        typeStyle(14, _C.accent, weight: FontWeight.w600),
      );
      final total = tab.width + 5 + arrow.width;
      final x = (w - total) / 2, cy = face.center.dy;
      tab.paint(c, Offset(x, cy - tab.height / 2));
      arrow.paint(c, Offset(x + tab.width + 5, cy - arrow.height / 2 - 1));
      c.restore();
    });
  }

  void _chips(Canvas c, GhostCompleteFieldGeo g) {
    final p = s.chipsPose;
    if (p.show <= 0) return;
    final origin = s._chipOrigin(g);
    final stretch = s.stretch;
    var x = 0.0;
    for (var index = 0; index < s.chips.length; index++) {
      final label = s.chips[index];
      final width = GhostCompleteFieldState.chipWidth(label);
      final pop = _M.easeOutBack(
        _M.clamp01((p.show - index * _M.chipGap) / _M.chipS),
        1.5,
      );
      final picked = p.pick == index;
      final other = p.pick >= 0 && !picked;
      final leave = other
          ? 1 - _M.clamp01(p.take * 3)
          : 1 - _M.seg(p.take, .6, .92);
      final travel = picked
          ? -(x + GhostCompleteFieldGeo.chipsLeft - 2) *
                _M.easeInOutCubic(_M.seg(p.take, 0, .55))
          : (other ? 10 * p.take : 0.0);
      final sp = picked ? _M.easeOutBack(_M.seg(p.take, .05, .6), 1.4) : 0.0;
      final scaleX = picked ? 1 + (stretch / math.max(1, width) - 1) * sp : 1.0;
      final scaleY = picked ? 1 - .14 * sp : 1.0;
      final labelOpacity = picked ? 1 - _M.seg(p.take, .08, .38) : 1.0;
      final opacity = _M.clamp01(pop * 2) * leave;
      final left = origin.dx + x + travel;
      _group(c, opacity, () {
        c
          ..save()
          ..translate(left + width / 2, origin.dy + 13)
          ..scale(.8 + .2 * pop)
          ..translate(-width / 2, -13)
          ..save()
          ..translate(0, 13)
          ..scale(scaleX, scaleY)
          ..translate(0, -13);
        final shape = RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, width, 26),
          const Radius.circular(13),
        );
        c
          ..drawRRect(shape, _fill..color = rgb(0xFCE9E3))
          ..drawRRect(
            shape.deflate(1 / 6),
            _stroke
              ..strokeWidth = 1 / 3
              ..color = rgb(0xF3C9BC),
          )
          ..restore();
        final text = textPainter(label, GhostCompleteFieldState.chipStyle);
        _group(
          c,
          labelOpacity,
          () => text.paint(
            c,
            Offset((width - text.width) / 2, 13 - text.height / 2),
          ),
        );
        c.restore();
      });
      x += width + 8;
    }
  }

  void _send(Canvas c, GhostCompleteFieldGeo g) {
    c
      ..save()
      ..translate(g.margin + g.width - 16, g.navTop + 22)
      ..drawCircle(
        const Offset(0, 1),
        16,
        _fill
          ..color = rgb(_C.shade, .14)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1),
      )
      ..drawCircle(
        Offset.zero,
        16,
        _fill
          ..maskFilter = null
          ..color = ghostCompleteFieldMix(
            0xD5D8E0,
            0xD9472B,
            s.send.clamp(0.0, 1.0),
          ),
      )
      ..drawCircle(
        Offset.zero,
        15.5,
        _stroke
          ..strokeWidth = 1
          ..shader = _rim,
      );
    _stroke.shader = null;
    c
      ..translate(-16, -16)
      ..drawPath(
        _arrow,
        _stroke
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF),
      )
      ..restore();
  }

  void _finger(Canvas c, GhostCompleteFieldGeo g) {
    final p = s.dotPose;
    if (p.alpha <= .001) return;
    final at = s.fingerTargets(g)[p.target];
    final x = math.min(g.W - 30, at.dx + p.travel * _M.demoSwipe);
    final y = at.dy + (p.target == 4 ? 0 : (1 - p.alpha) * 8);
    _group(c, p.alpha, () {
      c
        ..save()
        ..translate(x, y)
        ..scale(p.scale)
        ..drawCircle(
          const Offset(0, 4),
          22,
          _fill
            ..color = rgb(_C.shade, .05)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        )
        ..drawCircle(
          Offset.zero,
          22,
          _fill
            ..maskFilter = null
            ..color = rgb(_C.shade, .14),
        )
        ..drawCircle(
          Offset.zero,
          21.5,
          _stroke
            ..strokeWidth = 1
            ..color = const Color(0xCCFFFFFF),
        )
        ..restore();
    });
  }

  @override
  void paint(Canvas canvas, Size size) {
    final g = s.geo;
    if (g == null || s.body == null) return;
    s._poses(s.now);
    _field(
      canvas,
      Offset(g.ccX, g.ccTop + (g.rowH - GhostCompleteFieldGeo.rowLine) / 2),
      s.ccPose,
      s.ccLayout,
      GhostCompleteFieldState.ccStyle,
      g.ccWidth,
      GhostCompleteFieldGeo.rowLine,
      GhostCompleteFieldGeo.rowLine,
      'Add people',
      _ccHint,
      _ccGhost,
    );
    _field(
      canvas,
      Offset(g.margin, g.bodyTop),
      s.bodyPose,
      s.bodyLayout,
      GhostCompleteFieldState.bodyStyle,
      g.width,
      g.bodyH,
      GhostCompleteFieldGeo.line,
      'Write your reply',
      _bodyHint,
      _bodyGhost,
    );
    _keycap(canvas, g, s.bodyPose, s.bodyLayout);
    _chips(canvas, g);
    _send(canvas, g);
    _finger(canvas, g);
  }

  @override
  bool shouldRepaint(_Live oldDelegate) => true;
}
