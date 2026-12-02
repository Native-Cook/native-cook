import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = DonutFlavourPickerMotion;

const _italic = 'DonutFlavourPickerInstrumentSerifItalic';
const _serif = 'DonutFlavourPickerInstrumentSerifRegular';
const _text = 0x2A1A14;

/// The three bundled doughnut photos (transparent PNGs, 320 x 320).
abstract final class DonutFlavourPickerResources {
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= _load();

  static Future<void> _load() async {
    for (final name in const ['strawberry', 'chocolate', 'matcha']) {
      final data = await rootBundle.load(
        'lib/blocks/pickers/donut_flavour_picker/assets/donut-$name.png',
      );
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      images[name] = (await codec.getNextFrame()).image;
    }
  }
}

/// Paints the whole screen; every text is laid out once.
class DonutFlavourPickerArt {
  DonutFlavourPickerArt(this.flavours, this.brand, this.action)
    : _words = [
        for (final f in flavours)
          textPainter(
            f.word,
            typeStyle(168, rgb(f.deep), family: _italic, lineHeight: 200),
            maxLines: 1,
          ),
      ],
      _names = [
        for (final f in flavours)
          textPainter(
            f.name,
            typeStyle(38, rgb(_text), family: _serif, kerning: -.5),
            maxLines: 1,
          ),
      ],
      _prices = [
        for (final f in flavours)
          textPainter(
            f.price,
            typeStyle(20, rgb(f.deep), weight: FontWeight.w800),
            maxLines: 1,
          ),
      ],
      _title = textPainter(
        'Doughnuts',
        typeStyle(30, rgb(_text), family: _italic),
        maxLines: 1,
      ),
      _brand = textPainter(
        brand,
        typeStyle(14, rgb(_text, .6), weight: FontWeight.w700),
        maxLines: 1,
      ),
      _counter = [
        textPainter('−', typeStyle(22, rgb(_text), weight: FontWeight.w600)),
        textPainter('2', typeStyle(18, rgb(_text), weight: FontWeight.w800)),
        textPainter('+', typeStyle(22, rgb(_text), weight: FontWeight.w600)),
      ],
      _action = textPainter(
        action,
        typeStyle(17, rgb(0xFFFFFF), weight: FontWeight.w700),
        maxLines: 1,
      ),
      _order = [0, 1, 2],
      _nameBaselines = <double>[],
      _priceTops = <double>[];

  final List<DonutFlavour> flavours;
  final String brand, action;
  final List<TextPainter> _words, _names, _prices, _counter;
  final TextPainter _title, _brand, _action;
  final List<int> _order;
  final List<double> _nameBaselines, _priceTops;
  double _notesWidth = -1;
  List<TextPainter> _notes = const [];

  final _paint = Paint()..filterQuality = FilterQuality.low;
  final _layer = Paint();
  final _shadow = Paint()
    ..color = const Color.fromRGBO(60, 30, 20, .22)
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _shadowOval = Rect.fromCenter(
    center: Offset.zero,
    width: _M.size * .72,
    height: _M.size * .11,
  );
  static final _pill = Paint()..color = const Color.fromRGBO(255, 255, 255, .7);

  void draw(
    Canvas canvas,
    Size size,
    EdgeInsets safe,
    double index,
    double landed,
  ) {
    final width = size.width, cy = size.height * .43;
    final base = index.floor(), fraction = index - base;
    final now = flavours[_M.wrap(base)], next = flavours[_M.wrap(base + 1)];
    _paint.color = Color(_M.mix(now.tint, next.tint, fraction));
    canvas.drawRect(Offset.zero & size, _paint);
    final deep = Color(_M.mix(now.deep, next.deep, fraction));

    for (var k = 0; k < flavours.length; k++) {
      final r = _M.offset(k, index);
      final alpha = .16 * (1 - _M.clamp(r.abs() * 1.4));
      if (alpha <= .001) continue;
      final word = _words[k];
      _fade(canvas, Rect.fromLTWH(-200, cy - 100, width + 400, 200), alpha);
      word.paint(canvas, Offset((width - word.width) / 2 + r * 140, cy - 100));
      canvas.restore();
    }

    // The title sits in a 34-point header row, shorter than its own line box, and is cut by it.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(24, safe.top + 8, width - 48, 34));
    _title.paint(canvas, Offset(24, safe.top + 8));
    canvas.restore();
    _brand.paint(
      canvas,
      Offset(
        width - 24 - _brand.width,
        safe.top + 8 + (34 - _brand.height) / 2,
      ),
    );

    _donuts(canvas, index, landed, width / 2, cy);

    final footerTop = size.height - safe.bottom - 14 - 58 - 12 - 96;
    final notesWidth = math.min(300.0, width - 48);
    if (notesWidth != _notesWidth) {
      _notesWidth = notesWidth;
      _notes = [
        for (final f in flavours)
          textPainter(
            f.notes,
            typeStyle(15, rgb(_text, .65), lineHeight: 21),
            width: notesWidth,
          ),
      ];
      _nameBaselines.clear();
      _priceTops.clear();
      for (var k = 0; k < flavours.length; k++) {
        final nameBase = _names[k].computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        final priceBase = _prices[k].computeDistanceToActualBaseline(
          TextBaseline.alphabetic,
        );
        _nameBaselines.add(nameBase);
        _priceTops.add(nameBase - priceBase);
      }
    }
    for (var k = 0; k < flavours.length; k++) {
      final opacity = 1 - _M.smooth(_M.offset(k, index).abs() / .5);
      if (opacity <= .001) continue;
      final y = footerTop + 10 * (1 - opacity);
      final faded = opacity < .999;
      if (faded)
        _fade(canvas, Rect.fromLTWH(0, footerTop - 20, width, 140), opacity);
      final name = _names[k], price = _prices[k], priceTop = _priceTops[k];
      name.paint(canvas, Offset(24, y));
      price.paint(canvas, Offset(width - 24 - price.width, y + priceTop));
      _notes[k].paint(
        canvas,
        Offset(24, y + math.max(name.height, priceTop + price.height) + 4),
      );
      if (faded) canvas.restore();
    }

    final actionY = footerTop + 96 + 12;
    canvas.drawRRect(
      RRect.fromLTRBR(
        24,
        actionY,
        152,
        actionY + 58,
        const Radius.circular(29),
      ),
      _pill,
    );
    var used = 0.0;
    for (final item in _counter) {
      used += item.width;
    }
    final space = (128 - used) / 3;
    var x = 24 + space / 2;
    for (final item in _counter) {
      item.paint(canvas, Offset(x, actionY + (58 - item.height) / 2));
      x += item.width + space;
    }
    final button = Rect.fromLTWH(164, actionY, width - 188, 58);
    _paint.color = deep;
    canvas.drawRRect(
      RRect.fromRectAndRadius(button, const Radius.circular(29)),
      _paint,
    );
    _action.paint(
      canvas,
      button.center - Offset(_action.width / 2, _action.height / 2),
    );
  }

  void _fade(Canvas canvas, Rect bounds, double alpha) {
    _layer.color = Color.fromRGBO(0, 0, 0, alpha);
    canvas.saveLayer(bounds, _layer);
  }

  void _donuts(
    Canvas canvas,
    double index,
    double landed,
    double cx,
    double cy,
  ) {
    // Farthest first, so the doughnut in front is drawn last.
    for (var i = 1; i < 3; i++) {
      final v = _order[i];
      var j = i - 1;
      while (j >= 0 &&
          _M.offset(_order[j], index).abs() < _M.offset(v, index).abs()) {
        _order[j + 1] = _order[j];
        j--;
      }
      _order[j + 1] = v;
    }
    for (final j in _order) {
      final image = DonutFlavourPickerResources.images[flavours[j].image];
      if (image == null) continue;
      final r = _M.offset(j, index);
      final x = cx + r * _M.gap;
      final scale = 1 - .5 * math.min(1, r.abs());
      final side = _M.size * scale;
      final squash = r.abs() < .02 ? _M.landing(landed) : 0.0;
      final turn = r * _M.gap / (side / 2);

      // The blur is drawn at full size and scaled with the doughnut (radius 12 x scale).
      canvas.save();
      canvas.translate(x, cy + side * .455);
      canvas.scale(scale);
      canvas.drawOval(_shadowOval, _shadow);
      canvas.restore();

      canvas.save();
      canvas.translate(x, cy + side / 2 * squash);
      canvas.scale(1 + squash, 1 - squash);
      canvas.rotate(turn);
      _paint.color = const Color(0xFF000000);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromLTWH(-side / 2, -side / 2, side, side),
        _paint,
      );
      canvas.restore();
    }
  }
}
