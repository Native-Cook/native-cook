import 'dart:async' show scheduleMicrotask;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'icons.dart';
import 'motion.dart';

typedef _K = NotchRadialMenuMetrics;

/// A tab bar whose top edge dips into a notch that cradles a round button. Tapping the button turns
/// its plus into a cross and fans the actions out of it: the chips leave from behind the button on
/// the left and sweep clockwise onto an arc above it, the furthest one leading. Tapping a chip picks
/// it and folds the fan away; tapping the cross folds it without a pick. The two tabs beside the
/// notch cross-fade from grey to lilac when picked.
///
/// The component is 340 x 204 pt, centred in the box it is given. [autoPlay] opens the menu, picks
/// the middle action, opens it again and picks the last one, in a 7 s loop. A tap takes over; 2 s
/// after the last one the menu closes, the first tab comes back and the loop starts again. Reduce
/// Motion: no loop, the button jumps and the chips fade in place.
///
/// The SF Symbols of the Swift build are drawn as paths (`icons.dart`).
class NotchRadialMenu extends StatefulWidget {
  const NotchRadialMenu({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.initialTab = 0,
    this.onSelect,
    this.onOpenChange,
    this.onTabChange,
  });

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`).
  final double? previewTime;

  /// The tab selected at first (0 Home, 1 Profile).
  final int initialTab;

  /// Called with the index of the action that was picked.
  final ValueChanged<int>? onSelect;

  /// Called when the menu opens or closes.
  final ValueChanged<bool>? onOpenChange;

  /// Called with the index of the tab that was selected.
  final ValueChanged<int>? onTabChange;

  static const double loop = _K.loop;
  static const items = ['Call', 'Message', 'Voice note'];
  static const tabs = ['Home', 'Profile'];

  @override
  State<NotchRadialMenu> createState() => NotchRadialMenuState();
}

/// Public for tests: the models and the clock rule.
class NotchRadialMenuState extends State<NotchRadialMenu>
    with SingleTickerProviderStateMixin, EngineClock {
  late final NotchRadialMenuModel film, live;
  final _repaint = ValueNotifier(0);
  late final _painter = _MenuPainter(this, _repaint);

  /// Loop time while the film plays, and the live model's own clock.
  double _t = 0, _clock = 0, _lastTouch = -100, _resumeAt = 0;

  /// The finger owns the menu (from the first tap until the loop starts again).
  bool _owned = false, _resuming = false;
  bool _semOpen = false;
  int _semTab = 0;
  Offset _origin = Offset.zero;

  bool get owned => _owned;
  bool get _auto => widget.autoPlay && !reducedMotion;
  bool get _filmShown => widget.previewTime != null || _auto && !_owned;

  /// The model on screen.
  NotchRadialMenuModel get shown => _filmShown ? film : live;

  @override
  void initState() {
    super.initState();
    film = NotchRadialMenuModel(
      NotchRadialMenu.items.length,
      initialTab: widget.initialTab,
    );
    live = NotchRadialMenuModel(
      NotchRadialMenu.items.length,
      initialTab: widget.initialTab,
    );
    _present();
    _semOpen = shown.isOpen;
    _semTab = shown.tab;
  }

  @override
  void didUpdateWidget(NotchRadialMenu old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay) {
      _present();
      wake();
    }
  }

  @override
  bool get moving => widget.previewTime == null && (_auto || live.busy());

  @override
  void onReducedMotion(bool reduced) {
    live
      ..reduced = reduced
      ..reset()
      ..now = _clock;
    _owned = false;
    _resuming = false;
    _t = 0;
    _present();
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    if (_auto && !_owned) {
      final before = _t;
      _t = (_t + dt) % _K.loop;
      if (_K.loop - _t < 1e-9) _t = 0;
      // The film's own picks, for the callback.
      final onSelect = widget.onSelect;
      if (onSelect != null) {
        for (var r = 0; r < 2; r++) {
          final at = _K.pickAt[r];
          if (before < at && _t >= at) {
            final pick = r == 0 ? film.count ~/ 2 : film.count - 1;
            scheduleMicrotask(() => onSelect(pick));
          }
        }
      }
    } else {
      _clock += dt;
      if (_auto && _owned) {
        if (!_resuming && _clock - _lastTouch >= _K.resumeAfter) {
          // Quiet for 2 s: fold the menu, bring the first tab back, start over once it settled.
          live.advanceTo(_clock);
          _setOpen(false);
          _pickTab(widget.initialTab.clamp(0, 1));
          _resuming = true;
          _resumeAt = _clock;
        } else if (_resuming && _clock - _resumeAt >= _K.settle) {
          _owned = false;
          _resuming = false;
          _t = 0;
        }
      }
    }
    _present();
  }

  void _present() {
    final preview = widget.previewTime;
    if (preview != null) {
      NotchRadialMenuFilm.at(preview % _K.loop, film);
    } else if (_auto && !_owned) {
      final was = film.isOpen;
      NotchRadialMenuFilm.at(_t, film);
      final callback = widget.onOpenChange;
      if (callback != null && was != film.isOpen) {
        final open = film.isOpen;
        scheduleMicrotask(() => callback(open));
      }
    } else {
      live.advanceTo(_clock);
    }
    if (shown.isOpen != _semOpen || shown.tab != _semTab) {
      _semOpen = shown.isOpen;
      _semTab = shown.tab;
      if (mounted) setState(() {});
    }
    _repaint.value++;
  }

  // MARK: touch

  /// The finger takes the menu over where the film is.
  void _takeOver() {
    if (_auto && !_owned) {
      live.copyFrom(film);
      _clock = _t;
    }
    if (_auto) _owned = true;
    _resuming = false;
    live.advanceTo(_clock);
    _lastTouch = _clock;
    HapticFeedback.lightImpact();
  }

  void _setOpen(bool open) {
    if (open == live.isOpen) return;
    live.setOpen(open);
    widget.onOpenChange?.call(open);
  }

  void _pickTab(int i) {
    if (live.pickTab(i)) widget.onTabChange?.call(i);
  }

  /// Tapping the button: plus opens, cross closes.
  void tapButton() {
    _takeOver();
    live.press.retarget(1, NotchRadialMenuKind.pulse, live.now);
    _setOpen(!live.isOpen);
    _changed();
  }

  void tapChip(int i) {
    if (!shown.isOpen) return;
    _takeOver();
    if (live.select(i)) widget.onSelect?.call(i);
    _changed();
  }

  void tapTab(int i) {
    _takeOver();
    _pickTab(i);
    _changed();
  }

  void _changed() {
    _present();
    wake();
  }

  final _place = NotchRadialMenuPlace();

  void _tapAt(Offset global) {
    final p = global - _origin;
    const center = Offset(_K.width / 2, _K.barTop);
    if ((p - center).distance <= _K.button / 2) return tapButton();
    final m = shown;
    if (m.isOpen) {
      for (var i = m.count - 1; i >= 0; i--) {
        notchRadialMenuPlace(
          i,
          m.count,
          reducedMotion ? 1 : m.chips[i].value(m.now),
          _place,
        );
        if ((p - Offset(_place.x, _place.y)).distance <=
            _K.chip / 2 * _place.scale)
          return tapChip(i);
      }
    }
    for (var i = 0; i < 2; i++) {
      if (_tabRect(i).contains(p)) return tapTab(i);
    }
  }

  static Rect _tabRect(int i) => Rect.fromCenter(
    center: Offset(
      i == 0 ? _K.tabInset : _K.width - _K.tabInset,
      _K.barTop + _K.barHeight / 2,
    ),
    width: _K.tabWidth,
    height: _K.barHeight,
  );

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      _origin = Offset(
        (size.width - _K.width) / 2,
        (size.height - _K.height) / 2,
      );
      Widget button(
        Rect r,
        String label,
        VoidCallback onTap, {
        bool selected = false,
      }) => Positioned.fromRect(
        rect: r.shift(_origin),
        child: Semantics(
          container: true,
          button: true,
          selected: selected,
          label: label,
          onTap: onTap,
          child: const SizedBox.expand(),
        ),
      );
      final m = shown;
      return Semantics(
        label: 'Action menu',
        hint: 'Tap the round button to open the actions.',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) => _tapAt(d.localPosition),
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _painter)),
              for (var i = 0; i < 2; i++)
                button(
                  _tabRect(i),
                  NotchRadialMenu.tabs[i],
                  () => tapTab(i),
                  selected: m.tab == i,
                ),
              if (m.isOpen)
                for (var i = 0; i < m.count; i++)
                  button(
                    Rect.fromCircle(
                      center: notchRadialMenuRest(i, m.count),
                      radius: _K.chip / 2,
                    ),
                    NotchRadialMenu.items[i],
                    () => tapChip(i),
                  ),
              button(
                Rect.fromCircle(
                  center: const Offset(_K.width / 2, _K.barTop),
                  radius: _K.button / 2,
                ),
                m.isOpen ? 'Close menu' : 'Open menu',
                tapButton,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// A chip's resting place on the arc (for its semantics box).
Offset notchRadialMenuRest(int i, int count) {
  final out = NotchRadialMenuPlace();
  notchRadialMenuPlace(i, count, 1, out);
  return Offset(out.x, out.y);
}

// MARK: painting

class _MenuPainter extends CustomPainter {
  _MenuPainter(this.s, Listenable repaint) : super(repaint: repaint);

  final NotchRadialMenuState s;

  static const _center = Offset(_K.width / 2, _K.barTop);
  static final _glow = Paint()
    ..shader = ui.Gradient.radial(_center, _K.glow, const [
      Color(0xFF3D2A70),
      Color(0xFF120B24),
    ]);
  static final _bar = Paint()..color = const Color(0xFF050505);
  static final _barPath = _buildBar();
  static final _cradle = Path()
    ..addArc(
      Rect.fromCircle(center: _center, radius: _K.notch - 1.5),
      .06 * 2 * math.pi,
      .38 * 2 * math.pi,
    );
  static final _cradlePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round
    ..shader = ui.Gradient.linear(
      Offset(0, _K.barTop - _K.notch + 1.5),
      Offset(0, _K.barTop + _K.notch - 1.5),
      const [Color(0x00C77DFF), Color(0xFFC77DFF)],
    );
  static final _buttonFace = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(0, -_K.button / 2),
      const Offset(0, _K.button / 2),
      const [Color(0xFFB06AF5), Color(0xFF7C3AED)],
    );
  static final _chipFace = Paint()
    ..shader = ui.Gradient.linear(
      const Offset(0, -_K.chip / 2),
      const Offset(0, _K.chip / 2),
      const [Color(0xFFE2A8FF), Color(0xFFB266F0)],
    );
  static final _chipCut = Paint()..shader = _chipFace.shader;
  static final _barCut = Paint()..color = const Color(0xFF050505);
  static final _dark = Paint();
  static final _white = Paint()..color = const Color(0xFFFFFFFF);
  static final _layer = Paint();
  static final _plusH = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: _K.plus, height: _K.plusLine),
    const Radius.circular(_K.plusLine / 2),
  );
  static final _plusV = RRect.fromRectAndRadius(
    Rect.fromCenter(center: Offset.zero, width: _K.plusLine, height: _K.plus),
    const Radius.circular(_K.plusLine / 2),
  );
  static final _chipBounds = Rect.fromCircle(
    center: Offset.zero,
    radius: _K.chip / 2 + 2,
  );
  static const _grey = Color(0xFF9A9A9A), _lilac = Color(0xFFC77DFF);
  static final _greyStyle = typeStyle(12, _grey, weight: FontWeight.w500);
  static final _lilacStyle = typeStyle(12, _lilac, weight: FontWeight.w500);

  final _place = NotchRadialMenuPlace();

  /// Swift's `NotchRadialMenuBar`, at the bar's own origin.
  static Path _buildBar() {
    const w = _K.width,
        h = _K.barHeight,
        mid = w / 2,
        r = _K.notch,
        f = _K.shoulder;
    const tc = _K.topCorner, bc = _K.bottomCorner;
    final reach = math.sqrt(r * r + 2 * r * f);
    final join = math.asin(f / (r + f));
    return Path()
      ..moveTo(0, tc)
      ..arcToPoint(const Offset(tc, 0), radius: const Radius.circular(tc))
      ..lineTo(mid - reach, 0)
      ..arcTo(
        Rect.fromCircle(center: Offset(mid - reach, f), radius: f),
        -math.pi / 2,
        math.pi / 2 - join,
        false,
      )
      ..arcTo(
        Rect.fromCircle(center: const Offset(mid, 0), radius: r),
        math.pi - join,
        -(math.pi - 2 * join),
        false,
      )
      ..arcTo(
        Rect.fromCircle(center: Offset(mid + reach, f), radius: f),
        math.pi + join,
        math.pi / 2 - join,
        false,
      )
      ..lineTo(w - tc, 0)
      ..arcToPoint(const Offset(w, tc), radius: const Radius.circular(tc))
      ..lineTo(w, h - bc)
      ..arcToPoint(const Offset(w - bc, h), radius: const Radius.circular(bc))
      ..lineTo(bc, h)
      ..arcToPoint(const Offset(0, h - bc), radius: const Radius.circular(bc))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final m = s.shown, now = m.now;
    final open = m.open.value(now), lit = m.tabTrack.value(now);
    canvas
      ..save()
      ..translate(s._origin.dx, s._origin.dy)
      ..drawRect(Rect.fromCircle(center: _center, radius: _K.glow), _glow)
      ..save()
      ..translate(0, _K.barTop)
      ..drawPath(_barPath, _bar)
      ..restore();

    // The light the open menu throws on the bottom of the cradle.
    final glow = .55 * clamp01(open);
    if (glow > .001) {
      _cradlePaint.color = Color.fromRGBO(255, 255, 255, glow);
      canvas.drawPath(_cradle, _cradlePaint);
    }

    for (var i = 0; i < 2; i++) {
      _tab(canvas, i, i == 0 ? 1 - lit : lit);
    }

    for (var i = 0; i < m.count; i++) {
      final p = m.chips[i].value(now);
      final opacity = clamp01(p / .3);
      if (opacity <= .001) continue;
      // Under reduced motion a chip does not travel: it fades in where it belongs.
      notchRadialMenuPlace(i, m.count, s.reducedMotion ? 1 : p, _place);
      canvas
        ..save()
        ..translate(_place.x, _place.y)
        ..rotate(_place.turn * math.pi / 180)
        ..scale(_place.scale * (1 + .12 * m.pulse[i].value(now)));
      final layered = opacity < .999;
      if (layered) {
        _layer.color = Color.fromRGBO(255, 255, 255, opacity);
        canvas.saveLayer(_chipBounds, _layer);
      }
      canvas.drawCircle(Offset.zero, _K.chip / 2, _chipFace);
      const ink = Color(0xFFFFFFFF);
      switch (i) {
        case 0:
          drawPhoneConnection(canvas, ink);
        case 1:
          drawEnvelopeBadge(canvas, ink, _chipCut);
        default:
          drawMic(canvas, ink);
      }
      if (layered) canvas.restore();
      canvas.restore();
    }

    // The button: violet with a plus, turning black with a cross.
    canvas
      ..save()
      ..translate(_center.dx, _center.dy)
      ..scale(1 - .06 * m.press.value(now))
      ..drawCircle(Offset.zero, _K.button / 2, _buttonFace);
    final dark = clamp01(open);
    if (dark > .001) {
      _dark.color = Color.fromRGBO(10, 10, 10, dark);
      canvas.drawCircle(Offset.zero, _K.button / 2, _dark);
    }
    canvas
      ..rotate(45 * open * math.pi / 180)
      ..drawRRect(_plusH, _white)
      ..drawRRect(_plusV, _white)
      ..restore()
      ..restore();
  }

  /// A tab: its grey and its lilac look lie on top of each other and cross-fade.
  void _tab(Canvas canvas, int i, double lit) {
    final cx = i == 0 ? _K.tabInset : _K.width - _K.tabInset;
    final label = NotchRadialMenu.tabs[i];
    for (var look = 0; look < 2; look++) {
      final alpha = look == 0 ? 1 - lit : lit;
      if (alpha <= .001) continue;
      final text = textPainter(label, look == 0 ? _greyStyle : _lilacStyle);
      // VStack(spacing: 5) of a 22 pt symbol frame and the label, centred in the bar.
      final top = _K.barTop + _K.barHeight / 2 - (22 + 5 + text.height) / 2;
      final layered = alpha < .999;
      if (layered) {
        _layer.color = Color.fromRGBO(255, 255, 255, alpha);
        canvas.saveLayer(
          Rect.fromLTWH(
            cx - _K.tabWidth / 2,
            _K.barTop,
            _K.tabWidth,
            _K.barHeight,
          ),
          _layer,
        );
      }
      final ink = look == 0 ? _grey : _lilac;
      canvas
        ..save()
        ..translate(cx, top + 11);
      if (i == 0) {
        drawHouse(canvas, ink, _barCut, filled: look == 1);
      } else {
        drawPerson(canvas, ink, filled: look == 1);
      }
      canvas.restore();
      text.paint(canvas, Offset(cx - text.width / 2, top + 27));
      if (layered) canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_MenuPainter old) => false;
}
