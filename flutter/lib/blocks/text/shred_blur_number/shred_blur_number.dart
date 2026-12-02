import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ShredBlurNumberMotion;

const _family = 'ShredBlurNumberArchivoBlackRegular';
const _dir = 'lib/blocks/text/shred_blur_number';
final _background = rgb(0xF063D4);
final _ink = rgb(0x14090F);

/// The two shaders, the poster face and the ink box of the default number, loaded once.
abstract final class ShredBlurNumberResources {
  static ui.FragmentProgram? shred, grain;
  static final _ink = <String, Rect>{};
  static Future<void>? _loading;
  static bool get ready => shred != null && grain != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    shred = await ui.FragmentProgram.fromAsset('$_dir/shred.frag');
    grain = await ui.FragmentProgram.fromAsset('$_dir/grain.frag');
    // The face is in the pubspec too; loading it here also gives tests the real glyphs.
    await (FontLoader(_family)
          ..addFont(rootBundle.load('$_dir/assets/ArchivoBlack-Regular.ttf')))
        .load();
    await measure('19');
  }

  /// The ink box of [text] at 100 pt, relative to where a `TextPainter` paints it, or null before [measure].
  static Rect? inkAt100(String text) => _ink[text];

  /// Rasterises [text] at 400 pt and finds its ink box (Flutter does not report glyph ink).
  static Future<void> measure(String text) async {
    if (_ink.containsKey(text)) return;
    final painter = _painter(text, 400);
    final w = (painter.width + 400).ceil(), h = (painter.height + 400).ceil();
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Offset(200, 200));
    final picture = recorder.endRecording();
    final image = await picture.toImage(w, h);
    picture.dispose();
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    painter.dispose();
    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (bytes.getUint8((y * w + x) * 4 + 3) > 127) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) {
      _ink[text] = Rect.zero;
      return;
    }
    _ink[text] = Rect.fromLTRB(
      (minX - 200) / 4,
      (minY - 200) / 4,
      (maxX + 1 - 200) / 4,
      (maxY + 1 - 200) / 4,
    );
  }

  static TextPainter _painter(String text, double size) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: _family,
        fontSize: size,
        color: const Color(0xFF000000),
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
  )..layout();
}

/// A festival poster on hot pink whose huge black number shreds into a comb of vertical strips, melts into a
/// grainy blur, comes back out through the strips and settles sharp again, strip by strip. The strips are a
/// fragment shader over the baked number; the blur is a layer, and a grain shader lies over the whole screen,
/// strongest while it is blurred.
///
/// Touch: a finger shreds the strips nearest to it first (amount 0.45, + 1 per 200 pt dragged sideways), the
/// strips slide with it, and dragging up or down blurs (1 per 240 pt). 2 s after the finger lifts everything
/// eases back over 0.8 s and the loop starts over. Reduce Motion: the clean poster, no touch.
class ShredBlurNumber extends StatefulWidget {
  const ShredBlurNumber({
    super.key,
    this.number = '19',
    this.brand = 'LATE FORMS',
    this.since = 'SINCE 2007',
    this.kicker = 'EDITION NINETEEN',
    this.headline = 'Nineteen years\nof loud letters.',
    this.dates = 'Oct 17 – 19',
    this.venue = 'Pier Hall, Dock 4',
    this.action = 'Get passes',
    this.hint = 'Drag across the number',
    this.autoPlay = false,
    this.previewTime,
  });

  final String number,
      brand,
      since,
      kicker,
      headline,
      dates,
      venue,
      action,
      hint;

  /// Shreds, blurs and resolves the number by itself, every [ShredBlurNumberMotion.loop] seconds.
  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo the loop).
  final double? previewTime;

  @override
  State<ShredBlurNumber> createState() => ShredBlurNumberState();
}

/// Where everything sits for one size.
class _Layout {
  _Layout(this.size, EdgeInsets safe, ShredBlurNumber w, Rect ink100) {
    final width = size.width;
    final fit = math.min(
      100 * (width - 48) / math.max(ink100.width, 1),
      100 * size.height * .3 / math.max(ink100.height, 1),
    );
    fontSize = fit.floorToDouble();
    final k = fontSize / 100;
    ink = Rect.fromLTRB(
      ink100.left * k,
      ink100.top * k,
      ink100.right * k,
      ink100.bottom * k,
    );
    numberHeight = ink.height + 2 * pad;

    final mono = textPainter(w.brand, _ShredPainter.mono);
    headerTop = safe.top + 12;
    ruleTop = headerTop + mono.height + 12;
    final headerBottom = ruleTop + 1.5;

    final kicker = textPainter(w.kicker, _ShredPainter.kickerStyle);
    final line = textPainter('Ag', _ShredPainter.headlineStyle).height;
    headLines = w.headline.split('\n').length;
    linePitch = line - 2;
    final headline = line * headLines - 2 * (headLines - 1);
    final dates = textPainter(w.dates, _ShredPainter.datesStyle).height;
    final venue = textPainter(w.venue, _ShredPainter.venueStyle).height;
    rowHeight = math.max(dates + 2 + venue, 48);
    final hint = textPainter(w.hint, _ShredPainter.hintStyle).height;
    final footer =
        kicker.height + 10 + headline + 20 + 1.5 + 16 + rowHeight + 20 + hint;
    footerTop = size.height - safe.bottom - 16 - footer;
    headlineTop = footerTop + kicker.height + 10;
    footRuleTop = headlineTop + headline + 20;
    rowTop = footRuleTop + 1.5 + 16;
    hintTop = rowTop + rowHeight + 20;
    numberTop = headerBottom + (footerTop - headerBottom - numberHeight) / 2;
    final label = textPainter(w.action, _ShredPainter.actionStyle);
    button = Rect.fromLTWH(
      width - 24 - (label.width + 48),
      rowTop + (rowHeight - 48) / 2,
      label.width + 48,
      48,
    );
  }

  static const pad = 72.0;
  final Size size;
  late final double fontSize,
      numberHeight,
      headerTop,
      ruleTop,
      footerTop,
      headlineTop,
      footRuleTop,
      rowTop,
      hintTop;
  late final double numberTop, linePitch, rowHeight;
  late final int headLines;
  late final Rect ink, button;

  Rect get numberRect => Rect.fromLTWH(0, numberTop, size.width, numberHeight);
}

class ShredBlurNumberState extends State<ShredBlurNumber>
    with SingleTickerProviderStateMixin, EngineClock {
  final _repaint = ValueNotifier(0);
  ui.FragmentShader? _shred, _grain;
  _Layout? _layout;
  Object? _layoutKey;
  ui.Image? numberImage;
  Object? _imageKey;
  EdgeInsets _safe = EdgeInsets.zero;
  double _dpr = 3;

  /// Where the loop's time starts, on the block's clock.
  double _origin = 0;

  /// True from a touch until the number is back at rest and the loop has started over.
  bool manual = false;
  final _amount = ShredTween(0),
      _blur = ShredTween(0),
      _drift = ShredTween(0),
      _focusMix = ShredTween(0);
  double _lead = 0, _focusX = 0;
  bool _dragging = false, _atFull = false, _atBlur = false;
  Offset _start = Offset.zero;
  double? _settleAt, _restartAt;

  bool get previewing => widget.previewTime != null;

  /// Seconds since the loop's origin (0 under Reduce Motion).
  double get elapsed {
    final preview = widget.previewTime;
    if (preview != null) return preview % _M.loop;
    return reducedMotion ? 0 : now - _origin;
  }

  /// (amount, lead, blur) drawn now.
  (double, double, double) get shown {
    if (manual) return (_amount.value(now), _lead, _blur.value(now));
    final preview = widget.previewTime;
    if (preview != null)
      return reducedMotion || !widget.autoPlay
          ? (0.0, 0.0, 0.0)
          : _M.stateAt(preview % _M.loop);
    if (!widget.autoPlay || reducedMotion) return (0, 0, 0);
    return _M.stateAt(math.max(0, (now - _origin) % _M.loop));
  }

  @override
  void initState() {
    super.initState();
    if (ShredBlurNumberResources.ready) {
      _shaders();
    } else {
      ShredBlurNumberResources.load().then((_) {
        if (!mounted) return;
        _shaders();
        setState(() {});
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _shaders() {
    _shred = ShredBlurNumberResources.shred!.fragmentShader();
    _grain = ShredBlurNumberResources.grain!.fragmentShader();
  }

  void _fontsChanged() {
    _layout = null;
    _imageKey = null;
    _repaint.value++;
  }

  @override
  void didUpdateWidget(ShredBlurNumber oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.number != widget.number) {
      ShredBlurNumberResources.measure(widget.number).then((_) {
        if (mounted) setState(_fontsChanged);
      });
    }
    _layout = null;
    _repaint.value++;
    wake();
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    numberImage?.dispose();
    _shred?.dispose();
    _grain?.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  void onReducedMotion(bool reduced) {
    manual = false;
    _origin = now;
    _repaint.value++;
  }

  /// The grain lives as long as the poster is on screen (Swift's timeline runs unless Reduce Motion).
  @override
  bool get moving => !reducedMotion && !previewing;

  @override
  void onTick(double now, double dt) {
    final settle = _settleAt;
    if (settle != null && now >= settle && !_dragging) {
      _settleAt = null;
      _amount.retarget(0, settle, _M.settle, Curves.easeInOut);
      _blur.retarget(0, settle, _M.settle, Curves.easeInOut);
      _drift.retarget(0, settle, _M.settle, Curves.easeInOut);
      _restartAt = settle + _M.settle;
    }
    final restart = _restartAt;
    if (restart != null && now >= restart && !_dragging) {
      _restartAt = null;
      _origin = restart;
      manual = false;
    }
    _repaint.value++;
  }

  _Layout? layoutFor(Size size) {
    final ink = ShredBlurNumberResources.inkAt100(widget.number);
    if (ink == null) return null;
    final key = (size, _safe, widget);
    if (_layout == null || _layoutKey != key) {
      _layout = _Layout(size, _safe, widget, ink);
      _layoutKey = key;
    }
    return _layout;
  }

  /// The number on its pink canvas, baked at the screen's resolution: the image the strips sample.
  ui.Image numberFor(_Layout l) {
    final key = (l.size, l.fontSize, widget.number, _dpr);
    final cached = numberImage;
    if (cached != null && _imageKey == key) return cached;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_dpr);
    final w = l.size.width, h = l.numberHeight;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = _background);
    final painter = TextPainter(
      text: TextSpan(
        text: widget.number,
        style: TextStyle(
          fontFamily: _family,
          fontSize: l.fontSize,
          color: _ink,
        ),
      ),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.noScaling,
    )..layout();
    painter.paint(
      canvas,
      Offset((w - l.ink.width) / 2 - l.ink.left, _Layout.pad - l.ink.top),
    );
    painter.dispose();
    final picture = recorder.endRecording();
    final image = picture.toImageSync((w * _dpr).ceil(), (h * _dpr).ceil());
    picture.dispose();
    cached?.dispose();
    _imageKey = key;
    return numberImage = image;
  }

  void _down(PointerDownEvent e) {
    if (reducedMotion || previewing) return;
    final current = shown;
    _dragging = true;
    manual = true;
    _settleAt = _restartAt = null;
    _start = e.localPosition;
    _amount.retarget(current.$1, now, 0, Curves.linear);
    _blur.retarget(current.$3, now, 0, Curves.linear);
    _lead = current.$2;
    _drift.retarget(0, now, 0, Curves.linear);
    _focusMix.retarget(0, now, 0, Curves.linear);
    _focusMix.retarget(1, now, 0.3, Curves.easeOut);
    HapticFeedback.lightImpact();
    _move(e.localPosition);
    wake();
  }

  void _move(Offset p) {
    if (!_dragging) return;
    final d = p - _start;
    _focusX = p.dx;
    final a = math.min(1.0, 0.45 + d.dx.abs() / 200);
    final b = math.min(1.0, d.dy.abs() / 240);
    _amount.retarget(a, now, 0.18, Curves.easeOut);
    _blur.retarget(b, now, 0.18, Curves.easeOut);
    _drift.retarget(d.dx * 0.35, now, 0.18, Curves.easeOut);
    // A tap when the strips are all out, and when the blur is full.
    if (a >= 1 && !_atFull) HapticFeedback.mediumImpact();
    if (b >= 1 && !_atBlur) HapticFeedback.lightImpact();
    _atFull = a >= 1;
    _atBlur = b >= 1;
    _repaint.value++;
  }

  void _up(PointerEvent e) {
    if (!_dragging) return;
    _dragging = false;
    _atFull = _atBlur = false;
    _settleAt = now + _M.userHold;
  }

  @override
  Widget build(BuildContext context) {
    _safe = MediaQuery.paddingOf(context);
    _dpr = MediaQuery.devicePixelRatioOf(context);
    final w = widget;
    return ColoredBox(
      color: _background,
      child: LayoutBuilder(
        builder: (context, box) {
          final l = layoutFor(box.biggest);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: _down,
            onPointerMove: (e) => _move(e.localPosition),
            onPointerUp: _up,
            onPointerCancel: _up,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label:
                        '${w.brand}, ${w.since}. ${w.kicker}. ${w.headline.replaceAll('\n', ' ')} ${w.dates}, ${w.venue}.',
                    hint: w.hint,
                    child: CustomPaint(painter: _ShredPainter(this, _repaint)),
                  ),
                ),
                if (l != null)
                  Positioned.fromRect(
                    rect: l.numberRect,
                    child: Semantics(
                      container: true,
                      label: w.number,
                      child: const SizedBox.expand(),
                    ),
                  ),
                if (l != null)
                  Positioned.fromRect(
                    rect: l.button,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: w.action,
                      child: const SizedBox.expand(),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ShredPainter extends CustomPainter {
  _ShredPainter(this.s, Listenable repaint) : super(repaint: repaint);
  final ShredBlurNumberState s;
  final _fill = Paint();
  final _shaderPaint = Paint();
  final _image = Paint()..filterQuality = FilterQuality.low;

  static final mono = TextStyle(
    fontFamily: '.AppleSystemUIFontMonospaced',
    fontFamilyFallback: const ['Menlo', 'CupertinoSystemText'],
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.4,
    color: _ink,
  );
  static final kickerStyle = mono.copyWith(color: _ink.withValues(alpha: .7));
  static final headlineStyle = TextStyle(
    fontFamily: _family,
    fontSize: 30,
    letterSpacing: -0.6,
    color: _ink,
  );
  static final datesStyle = typeStyle(17, _ink, weight: FontWeight.w700);
  static final venueStyle = typeStyle(
    15,
    _ink.withValues(alpha: .7),
    weight: FontWeight.w500,
  );
  static final actionStyle = typeStyle(
    16,
    _background,
    weight: FontWeight.w700,
  );
  static final hintStyle = typeStyle(
    13,
    _ink.withValues(alpha: .55),
    weight: FontWeight.w500,
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, _fill..color = _background);
    final l = s.layoutFor(size);
    final shred = s._shred, grain = s._grain;
    if (l == null || shred == null || grain == null) return;
    final (amount, lead, blur) = s.shown;
    final t = s.elapsed;
    final phase = 2 * math.pi * (t % _M.loop) / _M.loop;

    // The number, under the header and footer: shredded, zoomed towards the 9 and blurred.
    final image = s.numberFor(l);
    final screen = Offset.zero & size;
    final blurred = blur > 0.001;
    if (blurred) {
      final sigma = _M.maxBlur * blur;
      canvas.saveLayer(
        screen,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
      );
      // An opaque layer: the blur then has no transparent edge to darken against.
      canvas.drawRect(screen, _fill..color = _background);
    }
    final anchor = Offset(size.width * .68, l.numberTop + l.numberHeight / 2);
    paintAbout(canvas, anchor, scale: 1 + _M.zoom * blur, () {
      canvas.save();
      canvas.translate(0, l.numberTop);
      final rect = Rect.fromLTWH(0, 0, size.width, l.numberHeight);
      if (amount > 0.0005) {
        final manualFocus = s.manual ? s._focusMix.value(s.now) : 0.0;
        shred
          ..setFloat(0, size.width)
          ..setFloat(1, l.numberHeight)
          ..setFloat(2, amount)
          ..setFloat(3, lead)
          ..setFloat(4, s._focusX)
          ..setFloat(5, manualFocus)
          ..setFloat(6, phase)
          ..setFloat(7, s.manual ? s._drift.value(s.now) : 0)
          ..setImageSampler(0, image, filterQuality: FilterQuality.low);
        canvas.drawRect(
          rect,
          _shaderPaint
            ..color = const Color(0xFFFFFFFF)
            ..shader = shred,
        );
      } else {
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          rect,
          _image,
        );
      }
      canvas.restore();
    });
    if (blurred) canvas.restore();

    _header(canvas, l, size);
    _footer(canvas, l, size);

    // Film grain: faint all the time, strong while the number is blurred.
    grain
      ..setFloat(0, _M.grain + (_M.blurGrain - _M.grain) * blur)
      ..setFloat(1, ((t % _M.loop) * 24).floorToDouble());
    canvas.drawRect(
      screen,
      _shaderPaint
        ..color = const Color(0xFFFFFFFF)
        ..shader = grain,
    );
  }

  void _header(Canvas canvas, _Layout l, Size size) {
    final w = s.widget;
    final brand = textPainter(w.brand, mono),
        since = textPainter(w.since, mono);
    brand.paint(canvas, Offset(24, l.headerTop));
    // Tracking trails the last letter in SwiftUI too: the right edge is the advance plus the tracking.
    since.paint(canvas, Offset(size.width - 24 - since.width, l.headerTop));
    canvas.drawRect(
      Rect.fromLTWH(24, l.ruleTop, size.width - 48, 1.5),
      _fill..color = _ink,
    );
  }

  void _footer(Canvas canvas, _Layout l, Size size) {
    final w = s.widget;
    final kicker = textPainter(w.kicker, kickerStyle);
    kicker.paint(canvas, Offset(24, l.footerTop));
    final lines = w.headline.split('\n');
    for (var i = 0; i < lines.length; i++) {
      textPainter(
        lines[i],
        headlineStyle,
      ).paint(canvas, Offset(24, l.headlineTop + i * l.linePitch));
    }
    canvas.drawRect(
      Rect.fromLTWH(24, l.footRuleTop, size.width - 48, 1.5),
      _fill..color = _ink,
    );
    final dates = textPainter(w.dates, datesStyle),
        venue = textPainter(w.venue, venueStyle);
    final stack = dates.height + 2 + venue.height;
    final top = l.rowTop + (l.rowHeight - stack) / 2;
    dates.paint(canvas, Offset(24, top));
    venue.paint(canvas, Offset(24, top + dates.height + 2));
    canvas.drawRRect(
      RRect.fromRectAndRadius(l.button, const Radius.circular(24)),
      _fill..color = _ink,
    );
    final action = textPainter(w.action, actionStyle);
    action.paint(
      canvas,
      Offset(l.button.left + 24, l.button.top + (48 - action.height) / 2),
    );
    final hint = textPainter(w.hint, hintStyle);
    hint.paint(canvas, Offset((size.width - hint.width) / 2, l.hintTop));
  }

  @override
  bool shouldRepaint(_ShredPainter old) => false;
}
