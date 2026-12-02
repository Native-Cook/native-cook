import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';

typedef _M = CashbackCloudCardMotion;

const _dir = 'lib/blocks/rewards/cashback_cloud_card';
const _regular = 'CashbackCloudCardInterRegular';
const _semi = 'CashbackCloudCardInterSemiBold';
const _bold = 'CashbackCloudCardInterBold';
const _icons = 'CashbackCloudCardIonicons';

/// The cloud, the coin and its edge-on view, loaded once.
abstract final class CashbackCloudCardResources {
  static ui.Image? cloud, coin, edge;
  static Future<void>? _loading;
  static bool get ready => cloud != null && coin != null && edge != null;
  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    cloud = await _image('cloud.png');
    coin = await _image('coin.png');
    edge = await _image('coin-edge.png');
  }

  static Future<ui.Image> _image(String name) async {
    final data = await rootBundle.load('$_dir/assets/$name');
    final codec = await ui.instantiateImageCodec(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
    return (await codec.getNextFrame()).image;
  }
}

/// A rewards screen whose blue card holds a clay cloud with a coin on it: squeeze (press and hold) the
/// cloud and it rains six coins into "Cashback this week" and the main balance, then refills. The loop
/// plays the squeeze by itself; 3.5 s after a touch (and once the rain is over) it takes over again.
class CashbackCloudCard extends StatefulWidget {
  const CashbackCloudCard({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [CashbackCloudCardMotion.loop]).
  final double? previewTime;

  @override
  State<CashbackCloudCard> createState() => _CashbackCloudCardState();
}

class _CashbackCloudCardState extends State<CashbackCloudCard>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = CashbackCloudCardFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _CashbackCloudCardPainter(this, _repaint);
  double top = 0, dpr = 1;

  // CashbackCloudCardClock.
  bool running = false, _hold = false, _scripted = false;
  double _clock = 0,
      _squeeze = 0,
      _velocity = 0,
      _rainAt = -100,
      _lastTouch = -100,
      _loopT = 0;
  double? _releaseAt;
  int _landed = 0;
  int? _pointer;
  Offset _start = Offset.zero;

  bool get auto => widget.autoPlay && !reducedMotion;

  @override
  void initState() {
    super.initState();
    _sync();
    if (!CashbackCloudCardResources.ready) {
      CashbackCloudCardResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  void _fontsChanged() {
    _painter.drop();
    _repaint.value++;
  }

  void _sync() {
    final t = widget.previewTime;
    if (t != null) _M.at(t, frame);
  }

  @override
  void didUpdateWidget(CashbackCloudCard old) {
    super.didUpdateWidget(old);
    _sync();
    wake();
    _repaint.value++;
  }

  @override
  void onReducedMotion(bool reduced) => _repaint.value++;

  @override
  bool get moving => widget.previewTime == null && (auto || running);

  @override
  void onTick(double now, double dt) {
    final wall = math.min(.5, dt);
    _clock += wall;
    if (_releaseAt != null && _clock >= _releaseAt!) {
      _releaseAt = null;
      _touch(false);
    }
    _step(wall);
    _repaint.value++;
  }

  void _step(double wall) {
    if (auto &&
        !_hold &&
        _clock - _lastTouch > 3.5 &&
        (_scripted || _clock - _rainAt > 9)) {
      if (!_scripted) {
        _scripted = true;
        _loopT = 0;
      }
      _loopT = (_loopT + wall).remainder(_M.loop);
      _M.at(_loopT, frame);
      return;
    }
    _scripted = false;
    final dt = math.min(wall, .05);
    _velocity += (300 * ((_hold ? 1.0 : 0) - _squeeze) - 12 * _velocity) * dt;
    _squeeze += _velocity * dt;
    if (_hold && _squeeze > .8 && _clock - _rainAt > 9) _rainAt = _clock;
    final rainU = _clock - _rainAt < 9 ? _clock - _rainAt : -1.0;
    var n = 0;
    for (var i = 0; i < 6; i++) {
      if (rainU >= 0 && _M.coinK(rainU, i) >= 1) n++;
    }
    if (n != _landed) {
      _landed = n;
      if (n == 6) {
        HapticFeedback.mediumImpact();
      } else if (n > 0) {
        HapticFeedback.selectionClick();
      }
    }
    if (!auto &&
        !_hold &&
        rainU < 0 &&
        _squeeze.abs() < 1e-5 &&
        _velocity.abs() < 1e-5)
      running = false;
    frame
      ..squeeze = math.max(0, _squeeze)
      ..release = 0
      ..rainU = rainU >= 8 ? -1 : rainU
      ..refill = rainU >= 7 ? _M.smoother((rainU - 7) / 1) : 0;
  }

  void _touch(bool down) {
    _hold = down;
    _lastTouch = _clock;
    if (down) _scripted = false;
    running = true;
    wake();
  }

  Rect _touchRect(Size size) =>
      Rect.fromLTWH(36, top + 140, size.width - 72, 230);

  void _down(PointerDownEvent e, Size size) {
    if (widget.previewTime != null) return;
    if (_pointer != null) {
      _finish();
      return;
    }
    if (!_touchRect(size).contains(e.localPosition)) return;
    _pointer = e.pointer;
    _start = e.localPosition;
    _touch(true);
  }

  void _move(PointerMoveEvent e, Size size) {
    if (e.pointer != _pointer) return;
    if ((e.localPosition - _start).distance > 80 ||
        !_touchRect(size).contains(e.localPosition))
      _finish();
  }

  void _finish() {
    if (_pointer != null) _touch(false);
    _pointer = null;
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _painter.drop();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    top = MediaQuery.paddingOf(context).top;
    dpr = MediaQuery.devicePixelRatioOf(context);
    return ColoredBox(
      color: const Color(0xFFEEF3FF),
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final touch = _touchRect(size);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => _down(e, size),
            onPointerMove: (e) => _move(e, size),
            onPointerUp: (e) {
              if (e.pointer == _pointer) _finish();
            },
            onPointerCancel: (e) {
              if (e.pointer == _pointer) _finish();
            },
            child: Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: 'Rewards. Main balance and cashback this week',
                    child: CustomPaint(painter: _painter),
                  ),
                ),
                Positioned.fromRect(
                  rect: touch,
                  child: Semantics(
                    container: true,
                    button: true,
                    label:
                        'Cashback cloud. Press and hold to collect your cashback',
                    onTap: () {
                      if (widget.previewTime != null) return;
                      _touch(true);
                      _releaseAt = _clock + .6;
                    },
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

class _CashbackCloudCardPainter extends CustomPainter {
  _CashbackCloudCardPainter(this.state, Listenable repaint)
    : super(repaint: repaint);
  final _CashbackCloudCardState state;
  ui.Picture? _page;
  Object? _key;
  double _balanceX = 0;
  final _paint = Paint()..filterQuality = FilterQuality.medium;

  void drop() {
    _page?.dispose();
    _page = null;
    for (final p in _amounts.values) {
      p.dispose();
    }
    _amounts.clear();
  }

  static TextStyle _style(
    String family,
    double size,
    int color, {
    double tracking = 0,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: family,
    fontSize: size,
    color: Color(0xFF000000 | color),
    letterSpacing: tracking,
    fontFeatures: tabular ? const [ui.FontFeature.tabularFigures()] : null,
  );

  static TextPainter _layout(String text, TextStyle style) => TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();

  static double _draw(
    Canvas c,
    String text,
    double x,
    double y,
    TextStyle style,
  ) {
    final p = _layout(text, style);
    p.paint(c, Offset(x, y));
    final w = p.width;
    p.dispose();
    return w;
  }

  static String _money(double v) {
    final cents = (v * 100).round();
    final whole = (cents ~/ 100).toString();
    final grouped = StringBuffer();
    for (var i = 0; i < whole.length; i++) {
      if (i > 0 && (whole.length - i) % 3 == 0) grouped.write(',');
      grouped.write(whole[i]);
    }
    return '\$$grouped.${(cents % 100).toString().padLeft(2, '0')}';
  }

  ui.Picture _pagePicture(Size size) {
    final top = state.top, dpr = state.dpr;
    final key = (size, top, dpr);
    if (_page != null && key == _key) return _page!;
    _page?.dispose();
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder);
    final w = size.width - 32, y = top + 120;
    final fill = Paint();
    void rect(double x, double y, double w, double h, double r, int color) {
      fill.color = Color(0xFF000000 | color);
      c.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
        fill,
      );
    }

    void icon(int glyph, double x, double y, double s, int color) =>
        _draw(c, String.fromCharCode(glyph), x, y, _style(_icons, s, color));

    rect(0, 0, size.width, size.height, 0, 0xEEF3FF);
    _draw(
      c,
      'Rewards',
      20,
      top + 12 + (44 - 37) / 2 + 1 / 3,
      _style(_bold, 30, 0x1E2A4A, tracking: -.5),
    );
    rect(size.width - 64, top + 12, 44, 44, 22, 0xFFFFFF);
    icon(62591, size.width - 64 + 11.5, top + 12 + 11.5, 21, 0x1E2A4A);
    _balanceX =
        28 +
        _draw(
          c,
          'Main balance',
          20,
          top + 70 - 1 / 3,
          _style(_regular, 14, 0x5A6B8F),
        );
    // The card clips its contents like RN's overflow-hidden view.
    c.save();
    c.clipRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(16, y, w, 430),
        const Radius.circular(30),
      ),
    );
    fill.color = const Color(0xFF3D7BFF);
    c.drawRect(Rect.fromLTWH(16, y, w, 430), fill);
    rect(16, y + 280, w, 190, 40, 0xFFFFFF);
    c.restore();
    final newText = _layout('New', _style(_semi, 14, 0x1F7A45));
    final newWidth = (newText.width * dpr).ceil() / dpr + 28;
    newText.dispose();
    rect(size.width - 34 - newWidth, y + 18, newWidth, 30, 15, 0xD7F5E2);
    _draw(
      c,
      'New',
      size.width - 34 - newWidth + 14,
      y + 18 + 6.5 - 1 / 3,
      _style(_semi, 14, 0x1F7A45),
    );
    _draw(
      c,
      'Cashback this week',
      42,
      y + 306 + 53 + 4 + 1 / 3,
      _style(_regular, 16, 0x5A6B8F),
    );
    const hint = 'Squeeze the cloud to collect';
    final hintText = _layout(hint, _style(_semi, 14, 0x5A6B8F));
    final hx = (size.width - hintText.width - 26) / 2;
    hintText.dispose();
    icon(62300, hx, y + 448, 18, 0x5A6B8F);
    _draw(c, hint, hx + 26, y + 448 + 2 / 3, _style(_semi, 14, 0x5A6B8F));
    for (var i = 0; i < 2; i++) {
      final ry = y + 488 + i * 70;
      rect(16, ry, w, 60, 18, 0xFFFFFF);
      rect(30, ry + 12, 36, 36, 12, 0xE6EEFF);
      icon(i == 0 ? 61898 : 61955, 39, ry + 21, 18, 0x3D7BFF);
      _draw(
        c,
        i == 0 ? 'Corner Café' : 'Greenleaf Market',
        78,
        ry + 21 - 1 / 3,
        _style(_semi, 15, 0x1E2A4A),
      );
      final value = _layout(
        i == 0 ? r'+$0.12' : r'+$0.24',
        _style(_semi, 15, 0x1F7A45),
      );
      value.paint(c, Offset(size.width - 30 - value.width, ry + 21 - 1 / 3));
      value.dispose();
    }
    _key = key;
    return _page = recorder.endRecording();
  }

  final _amounts = <String, TextPainter>{};

  TextPainter _amount(String text, String family, double size) {
    if (_amounts.length > 40) {
      for (final p in _amounts.values) {
        p.dispose();
      }
      _amounts.clear();
    }
    return _amounts['$family$size$text'] ??= _layout(
      text,
      _style(family, size, 0x1E2A4A, tabular: true),
    );
  }

  void _image(Canvas c, ui.Image image, Rect dst, double alpha) {
    _paint.color = Color.fromRGBO(0, 0, 0, alpha);
    c.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      dst,
      _paint,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(_pagePicture(size));
    final f = state.frame, top = state.top, reduced = state.reducedMotion;
    final w = size.width - 32, y = top + 120;
    final fraction = f.fraction;
    _amount(
      _money(1284.5 + .36 * fraction),
      _semi,
      16,
    ).paint(canvas, Offset(_balanceX + 1 / 3, top + 68));
    _amount(
      '\$${(.36 * (1 - fraction)).toStringAsFixed(2)}',
      _bold,
      44,
    ).paint(canvas, Offset(42, y + 306));
    final cloud = CashbackCloudCardResources.cloud;
    final coin = CashbackCloudCardResources.coin,
        edge = CashbackCloudCardResources.edge;
    if (cloud == null || coin == null || edge == null) return;
    final base = y + 262;
    if (f.rainU >= 0) {
      for (var i = 0; i < 6; i++) {
        final k = _M.coinK(f.rainU, i);
        if (k <= 0 || k >= 1) continue;
        final cx = 16 + w * (.36 + ((i * 37) % 30) / 100);
        final cy = base - 30 + 78 * k * k;
        final spin = reduced ? 1.0 : math.cos(k * math.pi * 3 + i);
        final sx = spin.abs() < .3 ? 1.0 : spin.abs();
        final alpha = reduced ? 1 - k : 1 - _M.clamp((k - .85) / .15);
        _image(
          canvas,
          spin.abs() < .3 ? edge : coin,
          Rect.fromLTWH(cx - 23 * sx, cy - 23, 46 * sx, 46),
          alpha,
        );
      }
    }
    final sq = reduced ? 0.0 : .16 * f.squeeze + f.release * .16;
    final cw = w * .92 * (1 + sq * .6);
    final ch = cw * (560 / 900) * (1 - sq);
    _image(
      canvas,
      cloud,
      Rect.fromLTWH(16 + w / 2 - cw / 2, base - ch, cw, ch),
      1,
    );
    final a = math.max(f.rainU >= 0 ? 0.0 : 1.0, f.refill);
    if (a > 0) {
      final sz = 64 * (.6 + .4 * a);
      _image(
        canvas,
        coin,
        Rect.fromLTWH(16 + w * .6 - sz / 2, base - ch * .92 - sz * .2, sz, sz),
        a,
      );
    }
  }

  @override
  bool shouldRepaint(_CashbackCloudCardPainter old) => false;
}
