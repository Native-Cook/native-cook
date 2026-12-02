import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = TypedDestinationCardMotion;

/// The cities' photos, fetched once at 480 × 648 px (Swift's addresses) and bundled: nothing
/// loads from the network.
abstract final class TypedDestinationCardPhotos {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool get ready => images.length == typedDestinationCardCities.length;
  static Future<void> load() => ready ? Future.value() : (_loading ??= _load());

  static Future<void> _load() async {
    for (final city in typedDestinationCardCities) {
      final data = await rootBundle.load(
        'lib/blocks/cards/typed_destination_card/assets/photo-${city.photo}.jpg',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      images[city.photo] = (await codec.getNextFrame()).image;
    }
  }
}

/// A destination picker for an onboarding screen: a portrait photo crossed by a white search pill
/// in which a city is typed and deleted letter by letter. When a name is complete the photo
/// cross-fades to that city with a slight zoom and the map pin hops. A black pill button for the
/// current location sits underneath. Tapping the search pill moves on to the next city.
class TypedDestinationCard extends StatefulWidget {
  const TypedDestinationCard({
    super.key,
    this.cities = typedDestinationCardCities,
    this.autoPlay = true,
    this.buttonLabel = 'Current location',
    this.pillColor = const Color(0xFFFFFFFF),
    this.inkColor = const Color(0xFF141414),
    this.buttonColor = const Color(0xFF171717),
    this.buttonTextColor = const Color(0xFFFFFFFF),
    this.onSelect,
    this.onCurrentLocation,
    this.previewTime,
  });

  /// Typed one after another; the first is shown at rest.
  final List<TypedDestinationCardCity> cities;

  /// Types its way through the cities by itself, one every 2.6 s.
  final bool autoPlay;
  final String buttonLabel;
  final Color pillColor, inkColor, buttonColor, buttonTextColor;

  /// Called with the index of the city a tap on the pill moves to.
  final ValueChanged<int>? onSelect;
  final VoidCallback? onCurrentLocation;

  /// Freezes the autoplay at this loop time (seconds, taken `% loop`).
  final double? previewTime;

  @override
  State<TypedDestinationCard> createState() => TypedDestinationCardState();
}

class TypedDestinationCardState extends State<TypedDestinationCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final sim = TypedDestinationCardSim();
  final frame = ValueNotifier<int>(0);
  List<int> _lengths = const [];

  /// Keeps the clock running for a change under reduced motion (Swift's `settling`).
  double _settleUntil = -1;

  // Press state of the pill (0) and the button (1): pressed, when it changed, scale it left.
  final _pressed = [false, false];
  final _pressAt = [-10.0, -10.0];
  final _pressFrom = [1.0, 1.0];
  static const _pressScale = [.98, .97];
  int? _down;

  /// The text in the pill now.
  String get typed {
    final cities = widget.cities;
    if (cities.isEmpty) return '';
    final (city, count) = _M.typedText(
      sim.time - sim.startedAt,
      sim.fromCity,
      sim.fromLength,
      sim.to,
      _lengths[sim.to],
    );
    return cities[city].name.substring(0, count.clamp(0, _lengths[city]));
  }

  bool get _auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _lengths = [for (final c in widget.cities) c.name.length];
    if (!TypedDestinationCardPhotos.ready) {
      TypedDestinationCardPhotos.load().then(
        (_) {
          if (mounted) frame.value++;
        },
        onError: (Object e, StackTrace s) => FlutterError.reportError(
          FlutterErrorDetails(exception: e, stack: s),
        ),
      );
    }
    _sync();
  }

  @override
  void didUpdateWidget(TypedDestinationCard old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        !listEquals(old.cities, widget.cities) ||
        old.previewTime != widget.previewTime) {
      _lengths = [for (final c in widget.cities) c.name.length];
      _sync();
      wake();
    }
  }

  @override
  void onReducedMotion(bool reduced) => _sync();

  void _sync() {
    final preview = widget.previewTime;
    if (preview != null) {
      sim
        ..time = 0
        ..looping = true;
      if (widget.cities.length == 3) {
        sim
          ..steady(_lengths)
          ..advance(preview % _M.loop, _lengths, false);
      } else {
        sim.rest(_lengths);
      }
      frame.value++;
      return;
    }
    sim.looping = _auto;
    if (_auto && widget.cities.length == 3) {
      sim.steady(_lengths);
    } else {
      sim.rest(_lengths);
    }
    frame.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (!reducedMotion || now < _settleUntil) return true;
    for (var i = 0; i < 2; i++) {
      if (now - _pressAt[i] < _M.pressTime) return true;
    }
    return false;
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    sim.advance(dt < .064 ? dt : .064, _lengths, reducedMotion);
    frame.value++;
  }

  double pressScale(int i) {
    final target = _pressed[i] ? _pressScale[i] : 1.0;
    final p = ease(_M.pressCurve, (now - _pressAt[i]) / _M.pressTime);
    return _pressFrom[i] + (target - _pressFrom[i]) * p;
  }

  void _press(int i, bool down) {
    if (_pressed[i] == down) return;
    _pressFrom[i] = pressScale(i);
    _pressed[i] = down;
    _pressAt[i] = now;
    if (down) HapticFeedback.lightImpact();
    frame.value++;
    wake();
  }

  static final _pillRect = RRect.fromRectAndRadius(
    const Rect.fromLTWH(_M.pillLeft, _M.pillTop, _M.pillWidth, _M.pillHeight),
    const Radius.circular(_M.pillHeight / 2),
  );
  static const _buttonRect = Rect.fromLTWH(
    0,
    _M.buttonTop,
    _M.width,
    _M.buttonHeight,
  );

  int? _hit(Offset p) {
    if (_pillRect.contains(p)) return 0;
    if (_buttonRect.contains(p)) return 1;
    return null;
  }

  void _onDown(PointerDownEvent e) {
    if (_down != null) return;
    _down = _hit(e.localPosition);
    if (_down != null) _press(_down!, true);
  }

  void _onMove(PointerMoveEvent e) {
    final i = _down;
    if (i == null) return;
    // A SwiftUI button lets go of its press once the finger leaves it by a margin.
    final rect = i == 0 ? _pillRect.outerRect : _buttonRect;
    _press(i, rect.inflate(30).contains(e.localPosition));
  }

  void _onUp(PointerUpEvent e) {
    final i = _down;
    _down = null;
    if (i == null) return;
    final fire = _pressed[i];
    _press(i, false);
    if (fire) _activate(i);
  }

  void _onCancel(PointerCancelEvent e) {
    final i = _down;
    _down = null;
    if (i != null) _press(i, false);
  }

  void _activate(int i) => i == 0 ? skip() : widget.onCurrentLocation?.call();

  /// A tap on the pill: on to the next city now; the loop waits before it carries on.
  void skip() {
    if (widget.cities.length <= 1 || widget.previewTime != null) return;
    sim.begin(sim.time, _lengths, reducedMotion);
    sim.nextAt =
        sim.time +
        _M.completeTime(sim.fromLength, _lengths[sim.to]) +
        _M.userHold;
    _settleUntil = now + _M.fadeTime + .2;
    frame.value++;
    wake();
    widget.onSelect?.call(sim.to);
  }

  @override
  void dispose() {
    frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cities = widget.cities;
    return Center(
      child: SizedBox(
        width: _M.width,
        height: _M.height,
        child: Listener(
          onPointerDown: _onDown,
          onPointerMove: _onMove,
          onPointerUp: _onUp,
          onPointerCancel: _onCancel,
          child: Stack(
            children: [
              Positioned.fill(child: CustomPaint(painter: _Painter(this))),
              Positioned.fromRect(
                rect: _pillRect.outerRect,
                child: ValueListenableBuilder<int>(
                  valueListenable: frame,
                  builder: (_, _, _) => Semantics(
                    button: true,
                    label: cities.isEmpty ? '' : cities[sim.to].name,
                    hint: 'Shows the next city',
                    onTap: skip,
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: _buttonRect,
                child: Semantics(
                  button: true,
                  label: widget.buttonLabel,
                  onTap: widget.onCurrentLocation,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Painter extends CustomPainter {
  _Painter(this.s) : super(repaint: s.frame);

  final TypedDestinationCardState s;

  static final _fill = Paint();
  static final _photo = Paint()..filterQuality = FilterQuality.medium;
  static final _shadow = Paint()
    ..color = rgb(0x000000, _M.pillShadowOpacity)
    ..maskFilter = const MaskFilter.blur(
      BlurStyle.normal,
      _M.pillShadowRadius / 2,
    );
  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = _M.targetStroke
    ..strokeCap = StrokeCap.round;
  static const _photoRect = Rect.fromLTWH(
    _M.photoLeft,
    0,
    _M.photoWidth,
    _M.photoHeight,
  );

  @override
  void paint(Canvas canvas, Size size) {
    final w = s.widget;
    final sim = s.sim;
    final cities = w.cities;
    final reduced = s.reducedMotion;
    final lengths = s._lengths;

    final elapsed = sim.time - sim.startedAt;
    final toLength = lengths.isEmpty ? 0 : lengths[sim.to];
    final shown = _M.typedText(
      elapsed,
      sim.fromCity,
      sim.fromLength,
      sim.to,
      toLength,
    );
    final since = elapsed - _M.completeTime(sim.fromLength, toLength);
    final text = cities.isEmpty
        ? ''
        : cities[shown.$1].name.substring(
            0,
            shown.$2.clamp(0, lengths[shown.$1]),
          );
    final fade = _M.smooth(since / _M.fadeTime);
    final zoom = reduced
        ? 1.0
        : 1 + _M.zoom * (1 - _M.easeOut(since / _M.zoomTime));
    final hop = reduced ? 0.0 : _M.pinHop(since);
    final caret =
        reduced || since < 0 || since % (_M.caretBlink * 2) < _M.caretBlink;

    // Photos: the base under the one fading in, which settles from a slight zoom.
    canvas
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(
          _photoRect,
          const Radius.circular(_M.photoRadius),
        ),
      );
    if (sim.base != sim.to && sim.base < cities.length) {
      _drawPhoto(canvas, cities[sim.base], 1, 1);
    }
    if (sim.to < cities.length) _drawPhoto(canvas, cities[sim.to], fade, zoom);
    canvas.restore();

    // The search pill.
    final pill = s.pressScale(0);
    paintAbout(canvas, TypedDestinationCardState._pillRect.center, () {
      final r = TypedDestinationCardState._pillRect;
      canvas
        ..drawRRect(r.shift(const Offset(0, _M.pillShadowY)), _shadow)
        ..drawRRect(r, _fill..color = w.pillColor);
      final pinX = _M.pillLeft + _M.pinLeft;
      final pinY = _M.pillTop + (_M.pillHeight - _M.pinHeight) / 2 + hop;
      canvas
        ..save()
        ..translate(pinX, pinY)
        ..drawPath(_M.pin, _fill..color = w.inkColor)
        ..drawCircle(
          const Offset(_M.pinWidth / 2, _M.pinWidth / 2),
          _M.pinHole,
          _fill..color = w.pillColor,
        )
        ..restore();
      final midY = _M.pillTop + _M.pillHeight / 2;
      final x = _M.pillLeft + _M.textLeft;
      var textWidth = 0.0;
      if (text.isNotEmpty) {
        final tp = textPainter(
          text,
          typeStyle(27, w.inkColor, weight: FontWeight.w400, kerning: -.4),
          maxLines: 1,
        );
        textWidth = tp.width;
        tp.paint(canvas, Offset(x, midY - tp.height / 2));
      }
      if (caret) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              x + textWidth + _M.caretGap,
              midY - _M.caretHeight / 2,
              _M.caretWidth,
              _M.caretHeight,
            ),
            const Radius.circular(_M.caretWidth / 2),
          ),
          _fill..color = w.inkColor,
        );
      }
    }, scale: pill);

    // The current location button.
    final button = s.pressScale(1);
    paintAbout(canvas, TypedDestinationCardState._buttonRect.center, () {
      const r = TypedDestinationCardState._buttonRect;
      canvas.drawRRect(
        RRect.fromRectAndRadius(r, const Radius.circular(_M.buttonHeight / 2)),
        _fill..color = w.buttonColor,
      );
      final label = textPainter(
        w.buttonLabel,
        typeStyle(17, w.buttonTextColor, weight: FontWeight.w600, kerning: -.2),
        maxLines: 1,
      );
      final total = 20 + _M.buttonGap + label.width;
      final left = r.center.dx - total / 2;
      canvas
        ..save()
        ..translate(left, r.center.dy - 10)
        ..drawPath(_M.target, _stroke..color = w.buttonTextColor)
        ..drawCircle(
          const Offset(10, 10),
          _M.targetDot,
          _fill..color = w.buttonTextColor,
        )
        ..restore();
      label.paint(
        canvas,
        Offset(left + 20 + _M.buttonGap, r.center.dy - label.height / 2),
      );
    }, scale: button);
  }

  void _drawPhoto(
    Canvas canvas,
    TypedDestinationCardCity city,
    double opacity,
    double scale,
  ) {
    if (opacity <= 0) return;
    paintAbout(canvas, _photoRect.center, () {
      final image = TypedDestinationCardPhotos.images[city.photo];
      if (image == null) {
        canvas.drawRect(_photoRect, _fill..color = rgb(city.tint, opacity));
        return;
      }
      final iw = image.width.toDouble(), ih = image.height.toDouble();
      final k = _photoRect.width / iw > _photoRect.height / ih
          ? _photoRect.width / iw
          : _photoRect.height / ih;
      final sw = _photoRect.width / k, sh = _photoRect.height / k;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh),
        _photoRect,
        _photo..color = Color.fromRGBO(0, 0, 0, opacity),
      );
    }, scale: scale);
  }

  @override
  bool shouldRepaint(_Painter old) => old.s != s;
}
