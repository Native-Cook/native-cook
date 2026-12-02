import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'dust.dart';
import 'motion.dart';

typedef _M = ClayPromptMotion;

/// The clay shader and the dust stamps, loaded once.
abstract final class ClayPromptResources {
  static ui.FragmentProgram? clay;
  static ui.Image? stamps;
  static Future<void>? _loading;
  static bool get ready => clay != null && stamps != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    clay = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/clay_prompt/clay.frag',
    );
    stamps = ClayPromptDust.makeAtlas();
  }
}

/// Theme colours (Swift's `ClayPromptTheme`).
abstract final class _C {
  static final page = rgb(0x121018),
      surface = rgb(0x1E1B26),
      line = rgb(0x2E2A3A);
  static final ink = rgb(0xF6F3FA), mute = rgb(0x9792A6), faint = rgb(0x5E596D);
  static final accent = rgb(0xFFB86B), accentInk = rgb(0x1E1206);
  static final tints = [
    rgb(0xFFA15A),
    rgb(0x6FA4FF),
    rgb(0xFFD86A),
    rgb(0x73D883),
  ];
}

TextStyle _inter(
  double size,
  Color color, [
  String weight = 'Regular',
  bool tabular = false,
]) => TextStyle(
  fontFamily: 'ClayPromptInter$weight',
  fontFamilyFallback: const ['Inter', 'CupertinoSystemText'],
  fontSize: size,
  color: color,
  fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
);

/// One word of the composer, laid out like Swift's `ClayPromptWordLayout` (17 pt, 24 tall, 2 pt sides,
/// 5 pt after, lines 26 apart).
class _Word {
  _Word(this.text, this.x, this.y, this.width, this.kind, this.complete);
  final String text;
  final double x, y, width;
  final int? kind;
  final bool complete;
}

/// A prompt box that turns words into clay. Type a scene: each thing it knows (a cat, a sofa, the
/// moon, a plant) pops out of its word as a clay token with a trail of dust. Generate lifts the tokens
/// into the card, melts them into one blob and opens it into a night room with the things in place.
/// Drag the picture down to melt it back; Remix melts it into the tokens again. Autoplay types
/// "a cat on a sofa under the moon" into the real field (unfocused), generates, drags and wipes, every 11 s.
class ClayPrompt extends StatefulWidget {
  const ClayPrompt({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [ClayPromptMotion.loop]).
  final double? previewTime;

  @override
  State<ClayPrompt> createState() => ClayPromptState();
}

class ClayPromptState extends State<ClayPrompt>
    with SingleTickerProviderStateMixin, EngineClock {
  static const _never = -1e9;

  final _repaint = ValueNotifier(0);
  final field = TextEditingController();
  final focus = FocusNode();
  final dust = ClayPromptDust();

  ClayPromptLayout? layout;

  /// The frame painted now, and the scripted frame at the moment of a takeover.
  final frame = ClayPromptFrame();
  final _last = ClayPromptFrame();
  final _takeoverFrame = ClayPromptFrame();
  final _scratch = ClayPromptFrame();

  // Swift's `ClayPromptDriver`.
  bool manual = false,
      useUserText = false,
      focused = false,
      generated = false,
      touchDown = false;
  int scriptedChars = 0;
  double _epoch = 0, lastTouch = _never, _takeoverAt = _never, _wipeRecover = 0;
  double? _wipeStart;
  double _baseG = 0, _endG = 0, _genStart = 0, _genDuration = 0;
  int _curve = 0;
  ClayPromptSpring _release = ClayPromptSpring(duration: .52, damping: 1);
  List<int> kinds = [], _shown = [];
  final slotKinds = [0, 1, 2, 3];
  final _oldPops = [0.0, 0.0, 0.0, 0.0], _popTargets = [0.0, 0.0, 0.0, 0.0];
  final _oldXs = [0.0, 0.0, 0.0, 0.0];
  final xs = [0.0, 0.0, 0.0, 0.0];
  double _popStart = _never;
  final _added = <int>{};
  String text = '';
  double _dragFrom = 0;
  bool _dragCaught = false, _dragFailed = false;

  /// The autoplay clock (loop time) and the dust simulated through it in 1/60 s steps.
  double clock = 0;
  int _dustSteps = 0;
  double _dustPreview = -1;

  /// The keyboard's lift, eased over 0.25 s.
  double _kbFrom = 0, _kbTo = 0, _kbAt = _never;

  /// Generate's own press (`ClayPromptPressStyle`).
  double _pressFrom = 1, _pressTo = 1, _pressAt = _never;

  bool _applying = false;
  String _wordsKey = '';
  final words = <_Word>[];
  double _caretX = 0, _caretY = 0;

  bool get autoPlay => widget.autoPlay;
  bool get scripted =>
      autoPlay && !reducedMotion && !manual && widget.previewTime == null;
  bool get _showsUserText => useUserText || reducedMotion || !autoPlay;

  double get keyboard {
    final u = clamp01((now - _kbAt) / .25);
    return _kbFrom + (_kbTo - _kbFrom) * _M.easeOut(u);
  }

  double get _genScale {
    final u = clamp01((now - _pressAt) / .15);
    return _pressFrom + (_pressTo - _pressFrom) * _M.easeOut(u);
  }

  @override
  void initState() {
    super.initState();
    field.addListener(_fieldChanged);
    focus.addListener(_focusChanged);
    manual = useUserText = !autoPlay;
    if (!ClayPromptResources.ready) {
      ClayPromptResources.load().then((_) {
        if (!mounted) return;
        _repaint.value++;
        wake();
      });
    }
  }

  @override
  void dispose() {
    field.dispose();
    focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ClayPrompt oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) _reset();
    _repaint.value++;
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    dust.reset();
  }

  /// Swift's `.onAppear` / `.onChange(of: reduced)`.
  void _reset() {
    manual = !autoPlay || reducedMotion;
    useUserText = manual;
    _epoch = now;
    clock = 0;
    _dustSteps = 0;
  }

  // MARK: animation of g (the scene's progress)

  double currentG(double t) {
    if (_genDuration <= 0) return _endG;
    final x = _M.seg(t - _genStart, 0, _genDuration);
    if (_curve == 2) {
      final value = _endG + _release.sample(t - _genStart).$1;
      if ((_baseG < _endG && value > _endG) ||
          (_baseG > _endG && value < _endG))
        return _endG;
      return value;
    }
    final a = _curve == 1 ? _M.cssEaseOut(x) : x;
    return _baseG + (_endG - _baseG) * a;
  }

  void animate(
    double to,
    double duration, [
    int curve = 0,
    double velocity = 0,
  ]) {
    _baseG = currentG(now);
    _endG = to;
    _genStart = now;
    _genDuration = math.max(.001, duration);
    _curve = curve;
    final v = (to > _baseG && velocity < 0) || (to < _baseG && velocity > 0)
        ? 0.0
        : velocity;
    _release = ClayPromptSpring(
      duration: _genDuration,
      damping: 1,
      displacement: _baseG - to,
      velocity: v,
    );
    lastTouch = curve == 0 ? now + duration : now;
    wake();
  }

  bool get _animating =>
      now - _genStart < _genDuration * (_curve == 2 ? 1.5 : 1) ||
      now - _popStart < 2 ||
      now - _kbAt < .25;

  void takeOver() {
    final f = frame;
    lastTouch = now;
    _wipeStart = null;
    if (f.clear > 0) {
      _wipeRecover = f.clear;
      _takeoverAt = now;
    }
    if (!manual) {
      final l = layout;
      scriptedChars = f.chars;
      _takeoverFrame.copyFrom(f);
      _takeoverAt = now;
      _wipeRecover = f.clear;
      _baseG = _endG = f.g;
      _genDuration = 0;
      var sum = 0.0;
      for (var i = 0; i < 4; i++) {
        _oldPops[i] = _popTargets[i] = f.pops[i];
        sum += f.pops[i];
      }
      _popStart = _never;
      kinds = [0, 1, 2];
      for (var i = 0; i < 4; i++) {
        slotKinds[i] = i;
        _oldXs[i] = _M.slotX(i, math.max(1, sum), l?.w ?? 393);
      }
      manual = true;
    }
    wake();
  }

  double _popAt(int i, double t) {
    final dt = t - _popStart;
    final isNew = i < kinds.length && _added.contains(kinds[i]);
    final a = reducedMotion
        ? _M.seg(dt, 0, .2)
        : 1 +
              (isNew ? ClayPromptSpring.pop : ClayPromptSpring.move)
                  .sample(dt)
                  .$1;
    return _oldPops[i] + (_popTargets[i] - _oldPops[i]) * a;
  }

  void _sampleXs(double t, List<double> out) {
    final w = layout?.w ?? 393;
    if (_popStart == _never) {
      for (var i = 0; i < 4; i++) {
        out[i] = _oldXs[i];
      }
      return;
    }
    final a = 1 + ClayPromptSpring.move.sample(t - _popStart).$1;
    for (var i = 0; i < 4; i++) {
      out[i] =
          _oldXs[i] +
          (_M.slotX(i, math.max(1, kinds.length).toDouble(), w) - _oldXs[i]) *
              a;
    }
  }

  void edit(String value) {
    final l = layout;
    if (l == null) return;
    takeOver();
    useUserText = true;
    final t = now, previous = _shown, next = _M.kinds(value);
    for (var i = 0; i < 4; i++) {
      _oldPops[i] = _popAt(i, t);
    }
    _sampleXs(t, _oldXs);
    _shown = next;
    _added
      ..clear()
      ..addAll(next.where((k) => !previous.contains(k)));
    kinds = next;
    for (var i = 0; i < next.length; i++) {
      slotKinds[i] = next[i];
    }
    for (var i = 0; i < 4; i++) {
      _popTargets[i] = i < next.length ? 1 : 0;
    }
    for (var i = 0; i < next.length; i++) {
      if (_added.contains(next[i])) {
        _oldPops[i] = 0;
        _oldXs[i] = _M.slotX(i, next.length.toDouble(), l.w);
      }
    }
    _popStart = t;
    final newest = next.lastWhere(_added.contains, orElse: () => -1);
    if (newest >= 0) {
      HapticFeedback.lightImpact();
      if (!reducedMotion) {
        final i = next.indexOf(newest);
        final from =
            _wordPoint(value, true, 30, newest) ??
            Offset(l.w / 2, l.composerTop + 30 - keyboard);
        dust.spawn(
          from,
          Offset(_M.slotX(i, next.length.toDouble(), l.w), l.tokenY - keyboard),
          newest,
          t - _epoch,
          0,
        );
      }
    }
    if (currentG(t) > .01) {
      animate(0, .6, 1);
      generated = false;
    }
    text = value;
    wake();
  }

  // MARK: frames

  /// Swift's `driver.sample` for the live frame (manual), into [frame].
  void _sampleManual() {
    final f = frame, t = now;
    f.chars = scriptedChars;
    final age = t - _takeoverAt;
    f.finger = _takeoverFrame.finger * (1 - _M.seg(age, 0, .15));
    f.fingerAt = _takeoverFrame.fingerAt;
    f.dragY = _takeoverFrame.dragY;
    f.press = 0;
    final w = _M.seg(age, 0, .2);
    final e = w < .5 ? 2 * w * w : 1 - math.pow(-2 * w + 2, 2) / 2;
    f.clear = _wipeRecover * (1 - e);
    f.g = currentG(t);
    for (var i = 0; i < 4; i++) {
      f.pops[i] = _popAt(i, t);
    }
    final start = _wipeStart;
    if (start != null) f.clear = _M.cssEaseOut(_M.seg(t - start, 0, .7));
  }

  /// The frame and the token slots for this paint; the dust is brought up to the same time.
  void prepare() {
    final l = layout;
    if (l == null) return;
    final preview = widget.previewTime;
    if (preview != null && autoPlay && !reducedMotion) {
      final t = preview % _M.loop;
      _M.frameAt(t, frame);
      _autoXs(l);
      if (_dustPreview != t) {
        _dustPreview = t;
        dust.reset();
        _dustSteps = 0;
        _runDust(t, l);
      }
    } else if (preview != null || manual) {
      if (preview != null) {
        // A still of the empty block.
        frame
          ..chars = 0
          ..g = 0
          ..clear = 0
          ..press = 0
          ..finger = 0;
        frame.pops.fillRange(0, 4, 0);
        for (var i = 0; i < 4; i++) {
          xs[i] = _M.slotX(i, 1, l.w);
        }
      } else {
        _sampleManual();
        _sampleXs(now, xs);
      }
    } else {
      _M.frameAt(clock, frame);
      _autoXs(l);
    }
  }

  void _autoXs(ClayPromptLayout l) {
    final sum = frame.pops[0] + frame.pops[1] + frame.pops[2] + frame.pops[3];
    for (var i = 0; i < 4; i++) {
      xs[i] = _M.slotX(i, math.max(1, sum), l.w);
    }
  }

  List<int> get shaderKinds =>
      manual && widget.previewTime == null ? slotKinds : const [0, 1, 2, 3];

  String get value {
    if (widget.previewTime != null) {
      return autoPlay && !reducedMotion
          ? _M.prompt.substring(0, frame.chars)
          : '';
    }
    return _showsUserText
        ? text
        : _M.prompt.substring(0, math.min(_M.prompt.length, frame.chars));
  }

  /// The loop's dust, stepped at 1/60 s from the start of the loop to [t] (spawns at their own step).
  void _runDust(double t, ClayPromptLayout l) {
    final target = (t * 60).floor();
    if (target < _dustSteps) {
      dust.reset();
      _dustSteps = 0;
    }
    final f = _scratch;
    if (_dustSteps == 0) {
      _M.frameAt(0, _last);
    }
    while (_dustSteps < target) {
      _dustSteps++;
      final tn = _dustSteps / 60;
      _M.frameAt(tn, f);
      for (var i = 0; i < 3; i++) {
        if (f.pops[i] > .02 && _last.pops[i] <= .02) {
          final from =
              _wordPoint(_M.prompt.substring(0, f.chars), false, f.chars, i) ??
              Offset(l.w / 2, l.composerTop + 30);
          dust.spawn(
            from,
            Offset(_M.slotX(i, i + 1.0, l.w), l.tokenY),
            i,
            tn,
            0,
          );
        }
      }
      if (f.g > .2 && f.g < .5 && !(_last.g > .2 && _last.g < .5)) {
        dust.spawn(
          Offset(l.cx, l.cy),
          Offset(l.cx, l.cy),
          -1,
          tn,
          _M.look(f.g).blobR,
        );
      }
      dust.step(1 / 60, f.g, f.clear, l.cx, l.cy);
      _last.copyFrom(f);
    }
  }

  // MARK: clock

  @override
  bool get moving {
    if (widget.previewTime != null || layout == null) return false;
    if (autoPlay && !reducedMotion) return true;
    if (_animating || dust.alive) return true;
    return !(reducedMotion || kinds.isEmpty);
  }

  @override
  void onTick(double t, double dt) {
    final l = layout;
    if (l == null) return;
    final step = math.min(dt, .1);
    if (scripted) {
      clock = (clock + step) % _M.loop;
      prepare();
      _runDust(clock, l);
    } else {
      prepare();
      _tickManual(l, step);
    }
    _syncField();
    _repaint.value++;
  }

  void _tickManual(ClayPromptLayout l, double dt) {
    final f = frame;
    if (!reducedMotion) {
      if (f.g > .2 && f.g < .5 && !(_last.g > .2 && _last.g < .5)) {
        dust.spawn(
          Offset(l.cx, l.cy),
          Offset(l.cx, l.cy),
          -1,
          now - _epoch,
          _M.look(f.g).blobR,
        );
      }
      dust.step(dt, f.g, f.clear, l.cx, l.cy);
    }
    if (f.g > .22 && _last.g <= .22) HapticFeedback.mediumImpact();
    if (f.g > .55 && _last.g <= .55) {
      HapticFeedback.heavyImpact();
      generated = true;
    }
    if (autoPlay &&
        !reducedMotion &&
        manual &&
        !focused &&
        !touchDown &&
        (f.g < .001 || f.g > .999) &&
        now - lastTouch > 2) {
      if (_wipeStart == null) {
        _wipeStart = now;
      } else if (f.clear > .999) {
        manual = false;
        useUserText = false;
        scriptedChars = 0;
        text = '';
        kinds = [];
        _shown = [];
        generated = false;
        _endG = _baseG = 0;
        _genDuration = 0;
        _wipeStart = null;
        _epoch = now;
        clock = 0;
        _dustSteps = 0;
        dust.reset();
        _M.frameAt(0, frame);
      }
    }
    _last.copyFrom(f);
  }

  /// The field holds what the composer shows; autoplay writes it without focusing it.
  void _syncField() {
    final v = value;
    if (field.text == v) return;
    _applying = true;
    field.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
    _applying = false;
  }

  void _fieldChanged() {
    if (_applying || widget.previewTime != null) return;
    final v = field.text;
    if (v == value && useUserText) return;
    edit(v);
  }

  void _focusChanged() {
    if (widget.previewTime != null) return;
    if (focus.hasFocus && !useUserText) {
      // The field keeps what the script had typed; the user edits from there.
      final shown = value;
      takeOver();
      text = shown;
      _shown = _M.kinds(shown);
      useUserText = true;
    } else if (focus.hasFocus) {
      takeOver();
    }
    focused = focus.hasFocus;
    lastTouch = now;
    wake();
  }

  // MARK: words

  /// Lays out [v] (cached on its inputs) and returns the centre of the word of [kind], if shown.
  Offset? _wordPoint(String v, bool user, int chars, int kind) {
    _layoutWords(v, user, chars);
    for (final w in words) {
      if (w.kind == kind) return Offset(w.x + w.width / 2, w.y + 12);
    }
    return null;
  }

  void _layoutWords(String v, bool user, int chars) {
    final l = layout;
    if (l == null) return;
    final key =
        '$v|$user|${chars >= _M.prompt.length}|${l.w}|${l.composerTop}|${keyboard.toStringAsFixed(2)}';
    if (key == _wordsKey) return;
    _wordsKey = key;
    words.clear();
    final ox = 16.0 + 12 + 2, oy = l.composerTop - keyboard + 12 + 2;
    final width = l.w - 32 - 24 - 4;
    var x = 0.0, y = 0.0;
    if (v.isEmpty) {
      _caretX = ox;
      _caretY = oy;
      return;
    }
    final parts = v.split(' ');
    for (var i = 0; i < parts.length; i++) {
      final word = parts[i];
      final tw = textPainter(word, _inter(17, _C.ink)).width;
      final size = tw + 4 + 5;
      if (x + size > width && x > 0) {
        x = 0;
        y += 26;
      }
      final k = _M.kind(word);
      final complete =
          k != null &&
          (user || i < parts.length - 1 || chars >= _M.prompt.length);
      words.add(_Word(word, ox + x, oy + y, tw + 4, k, complete));
      x += size;
    }
    _caretX = ox + x;
    _caretY = oy + y;
  }

  // MARK: touches

  Rect generateRect(ClayPromptLayout l) {
    final tw = textPainter(
      'Generate',
      _inter(16, _C.accentInk, 'SemiBold'),
    ).width;
    final w = 16 + 16 + 8 + tw + 16;
    final bottom = l.composerTop - keyboard + 120 - 12;
    return Rect.fromLTWH(l.w - 16 - 12 - w, bottom - 44, w, 44);
  }

  Rect remixRect(ClayPromptLayout l) {
    final tw = textPainter('Remix', _inter(14, _C.ink, 'Medium')).width;
    final w = 12 + tw + 12;
    return Rect.fromLTWH(l.cx + l.cardW / 2 - 4 - w, l.captionTop, w, 32);
  }

  bool get showsRemix => !autoPlay || generated;
  bool get generateEnabled => autoPlay || kinds.isNotEmpty;

  int _target = 0; // 1 generate, 2 remix, 3 card
  Offset _down = Offset.zero;
  final _velocity = <(double, Offset)>[];

  void _pointerDown(PointerDownEvent e) {
    final l = layout;
    if (l == null || widget.previewTime != null) return;
    final p = e.localPosition;
    _down = p;
    _velocity
      ..clear()
      ..add((now, p));
    _target = 0;
    if (generateRect(l).inflate(4).contains(p)) {
      _target = 1;
      if (generateEnabled && !reducedMotion) _press(.96);
    } else if (showsRemix &&
        clamp01((frame.g - .8) / .2) * (1 - frame.clear) > .01 &&
        remixRect(l).inflate(6).contains(p)) {
      _target = 2;
    } else if (Rect.fromLTWH(16, l.cardY, l.cardW, l.cardH).contains(p)) {
      _target = 3;
      takeOver();
      touchDown = true;
      _dragFrom = frame.g;
      _dragCaught = false;
      _dragFailed = false;
      if (_dragFrom >= .5) {
        _baseG = _endG = _dragFrom;
        _genDuration = 0;
      }
    }
    wake();
  }

  void _press(double to) {
    _pressFrom = _genScale;
    _pressTo = to;
    _pressAt = now;
  }

  void _pointerMove(PointerMoveEvent e) {
    if (_target != 3) return;
    final d = e.localPosition - _down;
    _velocity.add((now, e.localPosition));
    if (_velocity.length > 6) _velocity.removeAt(0);
    lastTouch = now;
    if (!_dragCaught && d.dx.abs() > 16) _dragFailed = true;
    if (!_dragFailed && d.dy > 8) _dragCaught = true;
    if (_dragFrom < .5 || !_dragCaught) return;
    _endG = _M.clamp01(_dragFrom - math.max(0, d.dy) / 340);
    _baseG = _endG;
    _genDuration = 0;
    _repaint.value++;
    wake();
  }

  void _pointerUp(PointerEvent e) {
    final l = layout;
    final target = _target;
    _target = 0;
    if (l == null) return;
    final p = e.localPosition;
    if (target == 1) {
      _press(1);
      if (e is PointerUpEvent &&
          generateRect(l).inflate(12).contains(p) &&
          generateEnabled) {
        takeOver();
        var sum = 0.0;
        for (final v in frame.pops) {
          sum += v;
        }
        if (sum >= .5 || kinds.isNotEmpty) {
          focus.unfocus();
          animate(1, reducedMotion ? .3 : 2.4 * (1 - currentG(now)));
        }
      }
    } else if (target == 2) {
      if (e is PointerUpEvent && remixRect(l).inflate(12).contains(p)) {
        takeOver();
        animate(0, reducedMotion ? .2 : .9, 1);
        generated = false;
      }
    } else if (target == 3) {
      touchDown = false;
      lastTouch = now;
      if (_dragFrom >= .5) {
        final dy = p.dy - _down.dy;
        var vy = 0.0;
        if (_velocity.length > 1) {
          final (t0, p0) = _velocity.first;
          final span = now - t0;
          if (span > 0) vy = (p.dy - p0.dy) / span;
        }
        final back = dy > 150 || vy > 900;
        animate(back ? 0 : 1, back ? .7 : .52, 2, -vy / 340);
        if (back) generated = false;
      }
    }
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final lift = math.max(0.0, mq.viewInsets.bottom - mq.padding.bottom);
    if (lift != _kbTo) {
      _kbFrom = keyboard;
      _kbTo = lift;
      _kbAt = now;
      WidgetsBinding.instance.addPostFrameCallback((_) => wake());
    }
    return ColoredBox(
      color: _C.page,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final l = ClayPromptLayout(
            size.width,
            size.height,
            mq.padding.top,
            mq.padding.bottom,
          );
          if (!l.same(layout)) {
            layout = l;
            _wordsKey = '';
            WidgetsBinding.instance.addPostFrameCallback((_) => wake());
          }
          final fieldTop = l.composerTop - keyboard + 12;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned.fill(
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _pointerDown,
                  onPointerMove: _pointerMove,
                  onPointerUp: _pointerUp,
                  onPointerCancel: _pointerUp,
                  child: Semantics(
                    label: generated
                        ? 'Picture: ${value.isEmpty ? _M.prompt : value}, sculpted in clay'
                        : 'Empty picture. Describe a scene below.',
                    hint: generated
                        ? 'Drag down to melt it back into the prompt'
                        : null,
                    child: CustomPaint(
                      painter: _ClayPainter(
                        this,
                        _repaint,
                        mq.devicePixelRatio,
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16 + 12,
                top: fieldTop,
                width: math.max(0, l.w - 32 - 24),
                height: 52,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: widget.previewTime == null ? focus.requestFocus : null,
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: Semantics(
                      label: 'Describe a scene',
                      textField: true,
                      child: EditableText(
                        controller: field,
                        focusNode: focus,
                        maxLines: 2,
                        style: _inter(17, const Color(0x00000000)),
                        cursorColor: const Color(0x00000000),
                        backgroundCursorColor: const Color(0x00000000),
                        selectionColor: const Color(0x00000000),
                        autocorrect: false,
                        enableSuggestions: false,
                        keyboardAppearance: Brightness.dark,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => focus.unfocus(),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: generateRect(l),
                child: Semantics(
                  button: true,
                  enabled: generateEnabled,
                  label: 'Generate',
                  child: const SizedBox.expand(),
                ),
              ),
              if (showsRemix)
                Positioned.fromRect(
                  rect: remixRect(l),
                  child: Semantics(
                    button: true,
                    label: 'Remix',
                    hint: 'Melts the picture back into clay on the prompt box',
                    child: const SizedBox.expand(),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ClayPainter extends CustomPainter {
  _ClayPainter(this.s, Listenable repaint, this.pixelRatio)
    : super(repaint: repaint);
  final ClayPromptState s;
  final double pixelRatio;

  final _shaderPaint = Paint();
  final _fill = Paint();
  final _stroke = Paint()..style = PaintingStyle.stroke;
  final _dashed = Path();
  Size? _dashedFor;
  ui.FragmentShader? _shader, _shader2;

  @override
  void paint(Canvas canvas, Size size) {
    final l = s.layout;
    if (l == null) return;
    s.prepare();
    final f = s.frame;
    final look = _M.look(f.g);
    final bounds = Offset.zero & size;

    // The dashed outline of the empty picture.
    final dashA = (1 - look.reveal * (1 - f.clear)) * .9;
    if (dashA > .001) _paintDashed(canvas, l, dashA);

    if (ClayPromptResources.ready) {
      if (s.reducedMotion) {
        if (1 - f.g > .001)
          _paintClay(canvas, bounds, l, 0, f, 1 - f.g, first: true);
        if (f.g > .001) _paintClay(canvas, bounds, l, 1, f, f.g, first: false);
      } else {
        _paintClay(canvas, bounds, l, f.g, f, 1, first: true);
        s.dust.draw(canvas, ClayPromptResources.stamps!);
      }
    }

    _paintBar(canvas, l);
    _paintHint(canvas, l, f);
    _paintCaption(canvas, l, f);
    _paintComposer(canvas, l, f);
    if (f.finger > 0) {
      final x = f.fingerAt == 0 ? l.w - 16 - 12 - 58 : l.cx + 40;
      final y = f.fingerAt == 0
          ? l.composerTop + 120 - 12 - 22
          : l.cardY + l.cardH * .4 + f.dragY;
      final r = 22 * (1 - .12 * f.press);
      canvas.drawCircle(
        Offset(x, y),
        r,
        _fill..color = Color.fromRGBO(255, 255, 255, .16 * f.finger),
      );
      canvas.drawCircle(
        Offset(x, y),
        r,
        _stroke
          ..strokeWidth = 1.5
          ..color = Color.fromRGBO(255, 255, 255, .55 * f.finger),
      );
    }
  }

  void _paintDashed(Canvas canvas, ClayPromptLayout l, double alpha) {
    final sz = Size(l.cardW - 1, l.cardH - 1);
    if (_dashedFor != sz) {
      _dashedFor = sz;
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(l.cx, l.cardY + l.cardH / 2),
          width: sz.width,
          height: sz.height,
        ),
        const Radius.circular(28),
      );
      final src = Path()..addRRect(r);
      _dashed.reset();
      for (final m in src.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 12) {
          _dashed.addPath(
            m.extractPath(d, math.min(d + 6, m.length)),
            Offset.zero,
          );
        }
      }
    }
    canvas.drawPath(
      _dashed,
      _stroke
        ..strokeWidth = 1.5
        ..color = _C.line.withValues(alpha: alpha),
    );
  }

  void _paintClay(
    Canvas canvas,
    Rect bounds,
    ClayPromptLayout l,
    double g,
    ClayPromptFrame f,
    double opacity, {
    required bool first,
  }) {
    final program = ClayPromptResources.clay!;
    final shader = first
        ? (_shader ??= program.fragmentShader())
        : (_shader2 ??= program.fragmentShader());
    final look = _M.look(g);
    final kinds = s.shaderKinds;
    final wipe = f.clear;
    final kb = s.keyboard;
    var sofa = false;
    for (var i = 0; i < 4; i++) {
      if (kinds[i] == 1 && f.pops[i] > .01) sofa = true;
    }
    final clock = s.widget.previewTime != null
        ? s.widget.previewTime! % _M.loop
        : (s.manual ? s.now - s._epoch : s.clock);
    for (var i = 0; i < 4; i++) {
      final k = kinds[i];
      final c = _M.composed(k, sofa, 16, l.cardY, l.cardW, l.cardH);
      final pose = _M.poseAt(
        g,
        s.xs[i],
        l.tokenY - kb,
        34,
        c.$1,
        c.$2,
        c.$3,
        l.cx,
        l.cy,
      );
      shader
        ..setFloat(i * 4, pose.$1)
        ..setFloat(i * 4 + 1, pose.$2)
        ..setFloat(i * 4 + 2, pose.$3)
        ..setFloat(i * 4 + 3, math.max(0, f.pops[i]) * (1 - wipe));
      final turn = s.reducedMotion
          ? 0.0
          : .28 * math.sin(clock * 1.1 + i * 1.7) * (1 - look.reveal * .6);
      final squash = pose.$4 + .5 * (f.pops[i] - 1).clamp(-.2, .2);
      shader
        ..setFloat(16 + i * 4, k.toDouble())
        ..setFloat(16 + i * 4 + 1, turn)
        ..setFloat(16 + i * 4 + 2, squash)
        ..setFloat(16 + i * 4 + 3, .6 + .4 * look.night);
    }
    shader
      ..setFloat(32, l.cx)
      ..setFloat(33, l.cy)
      ..setFloat(34, look.k)
      ..setFloat(35, look.pull)
      ..setFloat(36, 16)
      ..setFloat(37, l.cardY)
      ..setFloat(38, l.cardW)
      ..setFloat(39, l.cardH)
      ..setFloat(40, look.reveal)
      ..setFloat(41, look.night)
      ..setFloat(42, look.blobR)
      ..setFloat(43, 1 - wipe)
      ..setFloat(44, s.reducedMotion ? 0 : clock)
      ..setFloat(45, pixelRatio);
    _shaderPaint
      ..shader = shader
      ..color = Color.fromRGBO(255, 255, 255, opacity.clamp(0, 1));
    canvas.drawRect(bounds, _shaderPaint);
  }

  void _paintBar(Canvas canvas, ClayPromptLayout l) {
    final cy = l.barTop + 22;
    // Menu.
    final mc = Offset(16 + 20, cy);
    canvas.drawCircle(mc, 20, _fill..color = _C.surface);
    final o = mc - const Offset(10, 10);
    canvas.drawPath(
      Path()
        ..moveTo(o.dx + 4, o.dy + 6.5)
        ..lineTo(o.dx + 16, o.dy + 6.5)
        ..moveTo(o.dx + 4, o.dy + 13.5)
        ..lineTo(o.dx + 12, o.dy + 13.5),
      _stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..color = _C.ink,
    );
    _stroke.strokeCap = StrokeCap.butt;
    // Credits.
    final n = textPainter('24', _inter(15, _C.ink, 'SemiBold', true));
    final cw = 12 + 14 + 6 + n.width + 12;
    final cr = Rect.fromLTWH(l.w - 16 - cw, cy - 16, cw, 32);
    canvas.drawRRect(
      RRect.fromRectAndRadius(cr, const Radius.circular(16)),
      _fill..color = _C.surface,
    );
    _spark(canvas, Rect.fromLTWH(cr.left + 12, cy - 7, 14, 14), _C.accent);
    n.paint(canvas, Offset(cr.left + 12 + 14 + 6, cy - n.height / 2));
    // Title, centred between the two.
    final title = textPainter('Mold', _inter(17, _C.ink, 'SemiBold'));
    final mid = (16 + 40 + cr.left) / 2;
    title.paint(canvas, Offset(mid - title.width / 2, cy - title.height / 2));
  }

  static final _sparkPath = Path()
    ..moveTo(7, 1)
    ..cubicTo(7.6, 4.6, 9.4, 6.4, 13, 7)
    ..cubicTo(9.4, 7.6, 7.6, 9.4, 7, 13)
    ..cubicTo(6.4, 9.4, 4.6, 7.6, 1, 7)
    ..cubicTo(4.6, 6.4, 6.4, 4.6, 7, 1)
    ..close();

  void _spark(Canvas canvas, Rect r, Color color) {
    canvas
      ..save()
      ..translate(r.left, r.top)
      ..scale(r.width / 14, r.height / 14)
      ..drawPath(_sparkPath, _fill..color = color)
      ..restore();
  }

  void _paintHint(Canvas canvas, ClayPromptLayout l, ClayPromptFrame f) {
    var sum = 0.0;
    for (final p in f.pops) {
      sum += math.max(0.0, p);
    }
    final double a = (1 - math.min(1.0, f.g * 3)) * (1 - math.min(1.0, sum));
    if (a <= .001) return;
    final title = textPainter(
      'Describe a scene',
      _inter(20, _C.ink, 'SemiBold'),
    );
    final body = textPainter(
      'Its things turn into clay. Try a cat, a sofa, the moon or a plant.',
      _inter(15, _C.mute).copyWith(height: (18.15 + 3) / 15),
      width: l.cardW - 64,
      align: TextAlign.center,
    );
    final h = title.height + 8 + body.height;
    final top = l.cardY + l.cardH / 2 - h / 2;
    paintGroup(canvas, Rect.fromLTWH(16, l.cardY, l.cardW, l.cardH), a, () {
      title.paint(canvas, Offset(l.cx - title.width / 2, top));
      body.paint(canvas, Offset(l.cx - body.width / 2, top + title.height + 8));
    });
  }

  void _paintCaption(Canvas canvas, ClayPromptLayout l, ClayPromptFrame f) {
    final a = _M.clamp01((f.g - .8) / .2) * (1 - f.clear);
    if (a <= .001) return;
    final v = s.value;
    final remix = s.showsRemix;
    final rr = s.remixRect(l);
    final left = 16 + 4.0;
    final avail = (remix ? rr.left - 12 : l.cx + l.cardW / 2 - 4) - left;
    final quote = textPainter(
      '“${v.isEmpty ? _M.prompt : v}”',
      _inter(15, _C.mute),
      width: math.max(1, avail),
      maxLines: 1,
    );
    final cy = l.captionTop + 16;
    paintGroup(canvas, Rect.fromLTWH(0, l.captionTop - 4, l.w, 40), a, () {
      quote.paint(canvas, Offset(left, cy - quote.height / 2));
      if (remix) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rr, const Radius.circular(16)),
          _fill..color = _C.surface,
        );
        final t = textPainter('Remix', _inter(14, _C.ink, 'Medium'));
        t.paint(canvas, Offset(rr.left + 12, cy - t.height / 2));
      }
    });
  }

  void _paintComposer(Canvas canvas, ClayPromptLayout l, ClayPromptFrame f) {
    final top = l.composerTop - s.keyboard;
    final box = RRect.fromRectAndRadius(
      Rect.fromLTWH(16, top, l.w - 32, 120),
      const Radius.circular(24),
    );
    canvas.drawRRect(box, _fill..color = _C.surface);
    canvas.drawRRect(
      box.deflate(.5 / pixelRatio),
      _stroke
        ..strokeWidth = 1 / pixelRatio
        ..color = _C.line,
    );

    // Words.
    final v = s.value;
    final user = s._showsUserText;
    final chars = s.widget.previewTime != null
        ? f.chars
        : (user ? _M.prompt.length : f.chars);
    s._layoutWords(v, user, chars);
    final wordA = 1 - f.clear;
    if (wordA > .001) {
      paintGroup(canvas, Rect.fromLTWH(16, top, l.w - 32, 70), wordA, () {
        if (v.isEmpty) {
          const x = 16.0 + 12 + 2;
          if (s.focused) {
            _caret(canvas, x, top + 14);
          }
          final ph = textPainter('Describe a scene…', _inter(17, _C.faint));
          ph.paint(canvas, Offset(x + 2, top + 14 + 12 - ph.height / 2));
        } else {
          for (final w in s.words) {
            final k = w.kind;
            final tint = w.complete && k != null ? _C.tints[k] : null;
            if (tint != null) {
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(w.x, w.y, w.width, 24),
                  const Radius.circular(6),
                ),
                _fill..color = tint.withValues(alpha: .15),
              );
            }
            final p = textPainter(w.text, _inter(17, tint ?? _C.ink));
            p.paint(canvas, Offset(w.x + 2, w.y + 12 - p.height / 2));
          }
          final typing = !user && f.chars > 0 && f.chars < _M.prompt.length;
          if (s.focused || typing) _caret(canvas, s._caretX, s._caretY);
        }
      });
    }

    // Clay chip.
    final rowCy = top + 120 - 12 - 22;
    final clay = textPainter('Clay', _inter(14, _C.mute, 'Medium'));
    final chip = RRect.fromRectAndRadius(
      Rect.fromLTWH(16 + 12, rowCy - 16, clay.width + 24, 32),
      const Radius.circular(16),
    );
    canvas.drawRRect(
      chip.deflate(.5 / pixelRatio),
      _stroke
        ..strokeWidth = 1 / pixelRatio
        ..color = _C.line,
    );
    clay.paint(canvas, Offset(chip.left + 12, rowCy - clay.height / 2));

    // Generate.
    final gr = s.generateRect(l);
    final scale = (1 - .04 * f.press) * s._genScale;
    final enabled = s.generateEnabled;
    paintGroup(canvas, gr.inflate(4), enabled ? 1 : .4, () {
      paintAbout(canvas, gr.center, scale: scale, () {
        canvas.drawRRect(
          RRect.fromRectAndRadius(gr, const Radius.circular(22)),
          _fill..color = _C.accent,
        );
        _spark(
          canvas,
          Rect.fromLTWH(gr.left + 16, gr.center.dy - 8, 16, 16),
          _C.accentInk,
        );
        final t = textPainter('Generate', _inter(16, _C.accentInk, 'SemiBold'));
        t.paint(
          canvas,
          Offset(gr.left + 16 + 16 + 8, gr.center.dy - t.height / 2),
        );
      });
    });
  }

  void _caret(Canvas canvas, double x, double y) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 2, y, 2, 20),
        const Radius.circular(1),
      ),
      _fill..color = _C.accent,
    );
  }

  @override
  bool shouldRepaint(_ClayPainter oldDelegate) =>
      oldDelegate.pixelRatio != pixelRatio;
}
