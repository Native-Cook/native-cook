import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'model.dart';

typedef _K = SmartTokenInputMetrics;

/// A task composer that reads what is typed. A date word ("Wed", "tomorrow") turns blue and opens a
/// schedule menu under it; "/" opens a file menu whose row drops a file chip into the sentence. The
/// card grows a line at a time with a wobble of its bottom edge. In autoplay the script types into
/// the field's value without focusing it.
class SmartTokenInput extends StatefulWidget {
  const SmartTokenInput({
    super.key,
    this.autoPlay = false,
    this.previewTime,
    this.placeholder = 'Add a task',
    this.script = 'Send email to John on Wed',
    this.scriptMore = ' with a redesign proposal /f',
    this.listLabel = 'No list',
    this.scheduleTitle = 'Schedule',
    this.attachTitle = 'Attachment',
    this.attachLabel = 'File upload',
    this.fileName = 'Redesign.doc',
    this.today,
    this.accent = const Color(0xFF2F9BE0),
    this.onChangeText,
    this.onSchedule,
    this.onAttach,
    this.onSend,
    this.onCalendar,
    this.onList,
  });

  /// Length of the autoplay loop for the default script (seconds).
  static final double loop = SmartTokenInputModel.periodFor(
    'Send email to John on Wed',
    ' with a redesign proposal /f',
  );

  /// Types the script, picks a date and a file, clears the field and starts over.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, modulo the loop).
  final double? previewTime;
  final String placeholder, script, scriptMore, listLabel;
  final String scheduleTitle, attachTitle, attachLabel, fileName;

  /// The day date words are counted from (today when null).
  final DateTime? today;
  final Color accent;
  final ValueChanged<String>? onChangeText;
  final ValueChanged<DateTime>? onSchedule;
  final ValueChanged<String>? onAttach;
  final ValueChanged<String>? onSend;
  final VoidCallback? onCalendar, onList;

  @override
  State<SmartTokenInput> createState() => SmartTokenInputState();
}

const _ink = Color(0xFF1D1D1F);
const _iconInk = Color(0xFF3A3F47);
const _chipFill = Color(0xFFF1F3F5);

final _wordStyle = typeStyle(_K.fontSize, _ink);
final _chipStyle = typeStyle(12, rgb(0x555A62), weight: FontWeight.w500);
final _listStyle = typeStyle(12.5, _ink, weight: FontWeight.w500);

double _word(String s) => textPainter(s, _wordStyle, maxLines: 1).width;
double _chip(String s) => 30 + textPainter(s, _chipStyle, maxLines: 1).width;

/// Where the card's parts sit for a given list label.
class _Layout {
  _Layout(String listLabel) {
    listWidth =
        7 + 8.5 + 6 + textPainter(listLabel, _listStyle).width + 5 + 10 + 7;
    listX = _K.width - 6 - listWidth;
    calendarX = listX - 5 - 28;
    fieldWidth = calendarX - 6 - SmartTokenInputModel.fieldLeft;
  }

  late final double listWidth, listX, calendarX, fieldWidth;
}

class SmartTokenInputState extends State<SmartTokenInput>
    with SingleTickerProviderStateMixin, EngineClock {
  final field = TextEditingController();
  final focus = FocusNode();
  final _frame = ValueNotifier(0);
  late _Layout layout = _Layout(widget.listLabel);
  SmartTokenInputModel? _model;
  SmartTokenInputModel? _preview;
  double? _previewAt;
  bool _applying = false;

  SmartTokenInputModel get model => _model!;

  SmartTokenInputModel _fresh({required bool autoPlay}) => SmartTokenInputModel(
    script: widget.script,
    scriptMore: widget.scriptMore,
    today: widget.today ?? DateTime.now(),
    measureWord: _word,
    chipWidth: _chip,
    fieldWidth: layout.fieldWidth,
    autoPlay: autoPlay,
    still: reducedMotion,
    fileName: widget.fileName,
  );

  /// The model drawn: the live one, or a fresh one played up to `previewTime`.
  SmartTokenInputModel get shown {
    final p = widget.previewTime;
    if (p == null) return model;
    final t =
        p % SmartTokenInputModel.periodFor(widget.script, widget.scriptMore);
    if (_preview == null || _previewAt != t) {
      _preview = _fresh(autoPlay: true)..advanceTo(t);
      _previewAt = t;
    }
    return _preview!;
  }

  @override
  void initState() {
    super.initState();
    field.addListener(_edited);
    focus.addListener(_focusChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_model == null) {
      _model = _fresh(autoPlay: widget.autoPlay && widget.previewTime == null);
      wake();
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    if (_model == null) return;
    _model = _fresh(autoPlay: widget.autoPlay && widget.previewTime == null)
      ..startAt(now);
    _preview = null;
    _sync();
  }

  @override
  void didUpdateWidget(SmartTokenInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listLabel != widget.listLabel) {
      layout = _Layout(widget.listLabel);
    }
    _preview = null;
    _frame.value++;
    wake();
  }

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    _frame.dispose();
    super.dispose();
  }

  @override
  bool get moving =>
      widget.previewTime == null && _model != null && model.busy(now);

  @override
  void onTick(double now, double dt) {
    final before = model.value;
    model.advanceTo(now);
    if (model.value != before) widget.onChangeText?.call(model.value);
    _sync();
    _frame.value++;
  }

  void _sync() {
    final v = model.value;
    if (field.text == v) return;
    _applying = true;
    field.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
    _applying = false;
  }

  void _edited() {
    if (_applying || _model == null) return;
    model
      ..advanceTo(now)
      ..edit(field.text);
    widget.onChangeText?.call(model.value);
    _poke();
  }

  void _focusChanged() {
    model
      ..advanceTo(now)
      ..setFocused(focus.hasFocus);
    _sync();
    _poke();
  }

  void _poke() {
    _frame.value++;
    wake();
  }

  void _send() {
    focus.unfocus();
    if (model.pieces.isEmpty) return;
    widget.onSend?.call(model.value);
    model.wipe();
    _poke();
  }

  void _choose(int row) {
    model.advanceTo(now);
    if (model.menu != SmartTokenMenu.schedule) return;
    model.choose(row, byHand: true);
    HapticFeedback.lightImpact();
    widget.onSchedule?.call(model.days[row]);
    _poke();
  }

  void _attach() {
    model.advanceTo(now);
    if (model.menu != SmartTokenMenu.attach) return;
    model.attach(byHand: true);
    HapticFeedback.lightImpact();
    widget.onAttach?.call(widget.fileName);
    _sync();
    _poke();
  }

  // ------------------------------------------------------------ taps

  Offset? _downAt;
  int _target = -1;

  static Rect _row(double x, double y, int i) => Rect.fromLTWH(
    x + 4,
    y + _K.menuHeader + i * _K.menuRow,
    _K.menuWidth - 8,
    _K.menuRow,
  );

  /// 0..1 a schedule row, 10 the upload row, 20 the calendar, 21 the list button.
  int _hit(Offset p) {
    final m = model;
    if (m.menu == SmartTokenMenu.schedule) {
      for (var i = 0; i < m.days.length; i++) {
        if (_row(m.scheduleX, m.scheduleY, i).contains(p)) return i;
      }
    }
    if (m.menu == SmartTokenMenu.attach &&
        _row(m.attachX, m.attachY, 0).contains(p)) {
      return 10;
    }
    if (Rect.fromLTWH(layout.calendarX, 8, 28, 28).contains(p)) return 20;
    if (Rect.fromLTWH(layout.listX, 8, layout.listWidth, 28).contains(p)) {
      return 21;
    }
    return -1;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null) return;
    _downAt = e.localPosition;
    _target = _hit(e.localPosition);
  }

  void _up(PointerUpEvent e) {
    final at = _downAt;
    _downAt = null;
    if (at == null || _target < 0) return;
    if ((e.localPosition - at).distance > 12) return;
    if (_hit(e.localPosition) != _target) return;
    switch (_target) {
      case 10:
        _attach();
      case 20:
        widget.onCalendar?.call();
      case 21:
        widget.onList?.call();
      default:
        _choose(_target);
    }
  }

  // ------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    final m = shown;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerUp: _up,
      child: SizedBox(
        width: _K.width,
        height: _K.height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(painter: _Painter(this, _frame)),
            ),
            // The real field: it takes the keyboard, the sentence is drawn from its text.
            Positioned(
              left: SmartTokenInputModel.fieldLeft,
              top: _K.textTop,
              width: layout.fieldWidth,
              height: _K.line,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: focus.requestFocus,
                child: Semantics(
                  label: widget.placeholder,
                  textField: true,
                  child: EditableText(
                    controller: field,
                    focusNode: focus,
                    maxLines: 1,
                    style: _wordStyle.copyWith(color: const Color(0x00000000)),
                    cursorColor: const Color(0x00000000),
                    backgroundCursorColor: const Color(0x00000000),
                    autocorrect: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _send(),
                  ),
                ),
              ),
            ),
            Positioned(
              left: layout.calendarX,
              top: 8,
              width: 28,
              height: 28,
              child: Semantics(
                button: true,
                label: 'Schedule',
                onTap: widget.onCalendar,
              ),
            ),
            Positioned(
              left: layout.listX,
              top: 8,
              width: layout.listWidth,
              height: 28,
              child: Semantics(
                button: true,
                label: widget.listLabel,
                onTap: widget.onList,
              ),
            ),
            if (m.menu == SmartTokenMenu.schedule)
              for (var i = 0; i < m.days.length; i++)
                Positioned.fromRect(
                  rect: _row(m.scheduleX, m.scheduleY, i),
                  child: Semantics(
                    button: true,
                    label: SmartTokenInputModel.dayLabel(m.days[i]),
                    onTap: () => _choose(i),
                  ),
                ),
            if (m.menu == SmartTokenMenu.attach)
              Positioned.fromRect(
                rect: _row(m.attachX, m.attachY, 0),
                child: Semantics(
                  button: true,
                  label: widget.attachLabel,
                  onTap: _attach,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- icons

Path _svg(String data) {
  final path = Path();
  final tokens = RegExp(
    r'[MLCZ]|-?[\d.]+',
  ).allMatches(data).map((m) => m[0]!).toList();
  var i = 0;
  var command = 'M';
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if ('MLCZ'.contains(tokens[i])) command = tokens[i++];
    switch (command) {
      case 'M':
        path.moveTo(n(), n());
        command = 'L';
      case 'L':
        path.lineTo(n(), n());
      case 'C':
        path.cubicTo(n(), n(), n(), n(), n(), n());
      default:
        path.close();
    }
  }
  return path;
}

final _calendarIcon = _svg(
  'M5.25 2.75 L10.75 2.75 C12.13 2.75 13.25 3.87 13.25 5.25 L13.25 10.75 C13.25 12.13 12.13 13.25 10.75 13.25 '
  'L5.25 13.25 C3.87 13.25 2.75 12.13 2.75 10.75 L2.75 5.25 C2.75 3.87 3.87 2.75 5.25 2.75 Z M2.75 6.5 L13.25 6.5',
);
final _chevronIcon = _svg('M2.5 3.75 L5 6.25 L7.5 3.75');
final _uploadIcon = _svg(
  'M8 10.5 L8 3 M4.75 6.25 L8 3 L11.25 6.25 M3.25 13 L12.75 13',
);
final _clipIcon = _svg(
  'M11.03 7.49 L7.71 10.82 C6.46 12.07 4.43 12.07 3.18 10.82 C1.93 9.57 1.93 7.54 3.18 6.29 L6.93 2.55 '
  'C7.75 1.73 9.08 1.73 9.9 2.55 C10.72 3.37 10.72 4.69 9.9 5.52 L6.29 9.12 C5.88 9.53 5.22 9.53 4.81 9.12 '
  'C4.4 8.71 4.4 8.05 4.81 7.64 L7.78 4.67',
);

// ---------------------------------------------------------------- painting

class _Painter extends CustomPainter {
  _Painter(this.state, Listenable repaint) : super(repaint: repaint);
  final SmartTokenInputState state;

  static final _fill = Paint();
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  static final _cardShadow = Paint()
    ..color = const Color(0x14000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
  static final _menuShadow = Paint()
    ..color = const Color(0x1F000000)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _card = Path();

  @override
  void paint(Canvas canvas, Size size) {
    final s = state;
    final m = s.shown;
    final w = s.widget;
    final l = s.layout;
    final t = m.time;
    final reduced = s.reducedMotion;

    // the card, its bottom edge bowing as it gains or loses a line
    final h = m.cardHeight.value(t);
    final bow = m.bow(t);
    const r = _K.radius, cw = _K.width;
    _card
      ..reset()
      ..moveTo(r, 0)
      ..lineTo(cw - r, 0)
      ..arcToPoint(const Offset(cw, r), radius: const Radius.circular(r))
      ..lineTo(cw, h - r)
      ..arcToPoint(Offset(cw - r, h), radius: const Radius.circular(r))
      ..quadraticBezierTo(cw / 2, h + bow * 2, r, h)
      ..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))
      ..lineTo(0, r)
      ..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))
      ..close();
    canvas
      ..save()
      ..translate(0, 8)
      ..drawPath(_card, _cardShadow)
      ..restore()
      ..drawPath(_card, _fill..color = const Color(0xFFFFFFFF))
      ..save()
      ..clipPath(_card);

    // the checkbox
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(12, 13, 18, 18),
        const Radius.circular(5),
      ),
      _fill..color = const Color(0xFFEDEFF1),
    );

    _sentence(canvas, m, reduced);
    _buttons(canvas, m, l, w.accent, reduced);
    canvas.restore();

    // the two menus
    _menu(
      canvas,
      m.scheduleX,
      m.scheduleY,
      m.scheduleShown.value(t),
      w.scheduleTitle,
      m.days.length,
      (i) => SmartTokenInputModel.dayLabel(m.days[i]),
      _calendarIcon,
      m.highlight.value(t),
      reduced,
    );
    _menu(
      canvas,
      m.attachX,
      m.attachY,
      m.attachShown.value(t),
      w.attachTitle,
      1,
      (_) => w.attachLabel,
      _uploadIcon,
      0,
      reduced,
    );
  }

  void _sentence(Canvas canvas, SmartTokenInputModel m, bool reduced) {
    final s = state;
    final w = s.widget;
    final t = m.time;
    const left = SmartTokenInputModel.fieldLeft, top = _K.textTop;
    final caret = s.focus.hasFocus || (m.playing && m.pieces.isNotEmpty);
    final caretA = m.caretAlpha(t);

    // placeholder, with the caret at its start
    final ph = clamp01(m.placeholder.value(t));
    if (ph > 0) {
      final p = textPainter(
        w.placeholder,
        typeStyle(_K.fontSize, rgb(0xA3A8B0, (ph * 50).round() / 50)),
        maxLines: 1,
      );
      p.paint(canvas, Offset(left, top + (_K.line - p.height) / 2));
      if (s.focus.hasFocus && m.pieces.isEmpty) {
        _caret(canvas, left, top, caretA * ph);
      }
    }

    final alpha = clamp01(1 - m.wiped.value(t));
    if (alpha <= 0 || m.pieces.isEmpty) return;
    paintGroup(
      canvas,
      Rect.fromLTWH(left - 4, top - 4, s.layout.fieldWidth + 60, 200),
      alpha,
      () {
        final open = m.open;
        for (final p in m.pieces) {
          final x = left + p.x, y = top + p.y;
          final f = p.file;
          if (f != null) {
            _fileChip(canvas, x, y, p, m, reduced);
            continue;
          }
          final live = identical(p, open) && m.menu != SmartTokenMenu.none;
          final tinted = live || m.pickIndex == p.index;
          final text = textPainter(
            p.text,
            tinted ? _wordStyle.copyWith(color: w.accent) : _wordStyle,
            maxLines: 1,
          );
          text.paint(canvas, Offset(x, y + (_K.line - text.height) / 2));
        }
        // caret and ghost completion hang off the last piece
        final last = m.pieces.last;
        final spaced = m.value.endsWith(' ') || last.file != null;
        final cx = left + last.x + last.width + (spaced ? _K.gap : .5);
        final cy = top + last.y;
        if (caret) _caret(canvas, cx, cy, caretA);
        final word = open?.text.toLowerCase();
        if (word != null &&
            word.startsWith('/') &&
            _K.command.startsWith(word)) {
          final ghost = _K.command.substring(word.length);
          if (ghost.isNotEmpty) {
            final g = textPainter(
              ghost,
              typeStyle(_K.fontSize, rgb(0xB4B9C0)),
              maxLines: 1,
            );
            g.paint(canvas, Offset(cx + 1.5, cy + (_K.line - g.height) / 2));
          }
        }
      },
    );
  }

  void _caret(Canvas canvas, double x, double y, double a) {
    if (a <= 0) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y + 1.5, 1.5, 17),
        const Radius.circular(.75),
      ),
      _fill..color = _ink.withValues(alpha: clamp01(a)),
    );
  }

  /// A file in the sentence: a ring that spins while it loads, closes, and turns into a paperclip.
  void _fileChip(
    Canvas canvas,
    double x,
    double y,
    SmartTokenPiece p,
    SmartTokenInputModel m,
    bool reduced,
  ) {
    final age = m.time - p.file!.born;
    if (age < 0) return;
    final shown = reduced
        ? Curves.easeOut.transform(clamp01(age / .15))
        : spring(0, 1, age, stiffness: 420, damping: 20 / (2 * math.sqrt(420)));
    final a = clamp01(shown);
    if (a <= 0) return;
    final rect = Rect.fromLTWH(x, y, p.width, _K.line);
    final scale = reduced ? 1.0 : .8 + .2 * shown;
    // ring closing, then the paperclip
    final close = age < _K.chipLoad
        ? 0.0
        : Curves.easeOut.transform(clamp01((age - _K.chipLoad) / _K.chipClose));
    final clipAt = _K.chipLoad + _K.chipHold;
    final clip = age < clipAt
        ? 0.0
        : reduced
        ? Curves.easeOut.transform(clamp01((age - clipAt) / .15))
        : spring(
            0,
            1,
            age - clipAt,
            stiffness: 480,
            damping: 18 / (2 * math.sqrt(480)),
          );
    paintGroup(canvas, rect.inflate(4), a, () {
      paintAbout(canvas, rect.center, scale: scale, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(6)),
          _fill..color = _chipFill,
        );
        final icon = Offset(x + 5 + 7, y + _K.line / 2);
        final ringA = clamp01(1 - clip);
        if (ringA > 0) {
          final spin = reduced ? 0.0 : (age / _K.spin) * 2 * math.pi;
          final ringScale = reduced ? 1.0 : 1 - .6 * clip;
          canvas
            ..save()
            ..translate(icon.dx, icon.dy)
            ..rotate(spin)
            ..scale(math.max(.001, ringScale));
          _stroke
            ..strokeWidth = 1.5
            ..color = rgb(0x8A9099, ringA);
          final sweep = 2 * math.pi * (.72 + .28 * close);
          // SwiftUI's trim starts at 3 o'clock
          canvas
            ..drawArc(
              Rect.fromCircle(center: Offset.zero, radius: 5.25),
              0,
              sweep,
              false,
              _stroke,
            )
            ..restore();
        }
        final clipA = clamp01(clip);
        if (clipA > 0) {
          final cs = reduced ? 1.0 : .4 + .6 * clip;
          canvas
            ..save()
            ..translate(icon.dx, icon.dy)
            ..scale(math.max(.001, cs))
            ..translate(-7, -7);
          _stroke
            ..strokeWidth = 1.3
            ..color = rgb(0x6B717A, clipA);
          canvas
            ..drawPath(_clipIcon, _stroke)
            ..restore();
        }
        final text = textPainter(p.text, _chipStyle, maxLines: 1);
        text.paint(
          canvas,
          Offset(x + 5 + 14 + 4, y + (_K.line - text.height) / 2),
        );
      });
    });
  }

  void _buttons(
    Canvas canvas,
    SmartTokenInputModel m,
    _Layout l,
    Color accent,
    bool reduced,
  ) {
    // calendar, with the dot that says a day is set
    final cal = Rect.fromLTWH(l.calendarX, 8, 28, 28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cal, const Radius.circular(7)),
      _fill..color = _chipFill,
    );
    _stroke
      ..strokeWidth = 1.5
      ..color = _iconInk;
    canvas
      ..save()
      ..translate(cal.left + 6, cal.top + 6)
      ..drawPath(_calendarIcon, _stroke)
      ..restore();
    final d = m.dot.value(m.time);
    final dotA = clamp01(d);
    if (dotA > 0) {
      final c = cal.center + const Offset(11.5, -11.5);
      final scale = reduced ? 1.0 : math.max(0.0, d);
      canvas
        ..drawCircle(
          c,
          3.5 * scale,
          _fill..color = accent.withValues(alpha: dotA),
        )
        ..drawCircle(
          c,
          3.5 * scale,
          _stroke
            ..strokeWidth = 1.5 * scale
            ..color = rgb(0xFFFFFF, dotA),
        );
    }

    // the list button
    final list = Rect.fromLTWH(l.listX, 8, l.listWidth, 28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(list, const Radius.circular(8)),
      _fill..color = _chipFill,
    );
    var x = list.left + 7;
    canvas.drawCircle(
      Offset(x + 4.25, list.center.dy),
      3.5,
      _stroke
        ..strokeWidth = 1.5
        ..color = rgb(0xB4B9C0),
    );
    x += 8.5 + 6;
    final label = textPainter(state.widget.listLabel, _listStyle, maxLines: 1);
    label.paint(canvas, Offset(x, list.center.dy - label.height / 2));
    x += label.width + 5;
    _stroke
      ..strokeWidth = 1.6
      ..color = _iconInk;
    canvas
      ..save()
      ..translate(x, list.center.dy - 5)
      ..drawPath(_chevronIcon, _stroke)
      ..restore();
  }

  /// A small menu hanging under the card: a grey heading and rows, one of them highlighted.
  void _menu(
    Canvas canvas,
    double x,
    double y,
    double shown,
    String title,
    int rows,
    String Function(int) label,
    Path icon,
    double highlight,
    bool reduced,
  ) {
    final a = clamp01(shown);
    if (a <= 0 || rows == 0) return;
    final h = _K.menuHeader + rows * _K.menuRow + 4;
    final box = Rect.fromLTWH(0, 0, _K.menuWidth, h);
    final shape = RRect.fromRectAndRadius(box, const Radius.circular(12));
    final scale = reduced ? 1.0 : .95 + .05 * shown;
    canvas
      ..save()
      ..translate(x + _K.menuWidth / 2, y)
      ..scale(scale)
      ..translate(-_K.menuWidth / 2, 0);
    paintGroup(canvas, box.inflate(30).translate(0, 8), a, () {
      canvas
        ..drawRRect(shape.shift(const Offset(0, 8)), _menuShadow)
        ..drawRRect(shape, _fill..color = const Color(0xFFFFFFFF));
      final head = textPainter(
        title,
        typeStyle(11, rgb(0x9AA0A8), weight: FontWeight.w500),
        maxLines: 1,
      );
      head.paint(canvas, Offset(12, 2 + (_K.menuHeader - 2 - head.height) / 2));
      canvas
        ..save()
        ..clipRect(
          Rect.fromLTWH(4, _K.menuHeader, _K.menuWidth - 8, rows * _K.menuRow),
        )
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              4,
              _K.menuHeader + highlight * _K.menuRow,
              _K.menuWidth - 8,
              _K.menuRow,
            ),
            const Radius.circular(8),
          ),
          _fill..color = _chipFill,
        )
        ..restore();
      _stroke
        ..strokeWidth = 1.5
        ..color = _iconInk;
      for (var i = 0; i < rows; i++) {
        final top = _K.menuHeader + i * _K.menuRow;
        canvas
          ..save()
          ..translate(4 + 9, top + (_K.menuRow - 16) / 2)
          ..drawPath(icon, _stroke)
          ..restore();
        final t = textPainter(
          label(i),
          typeStyle(
            _K.fontSize,
            _ink,
          ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
          maxLines: 1,
        );
        t.paint(
          canvas,
          Offset(4 + 9 + 16 + 9, top + (_K.menuRow - t.height) / 2),
        );
      }
    });
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
