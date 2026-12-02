import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = ParcelLockerPickupMotion;

/// The wall, the open compartment and the parcel, decoded once.
abstract final class ParcelLockerPickupResources {
  static const _dir = 'lib/blocks/details/parcel_locker_pickup/assets';
  static ui.Image? wall, compartment, parcel;
  static Future<void>? _loading;

  static bool get ready => parcel != null;

  static Future<void> load() => _loading ??= () async {
    wall = await _decode('$_dir/wall.jpg');
    compartment = await _decode('$_dir/compartment.webp');
    parcel = await _decode('$_dir/parcel.webp');
  }();

  static Future<ui.Image> _decode(String asset) async {
    final buffer = await ui.ImmutableBuffer.fromAsset(asset);
    final codec = await ui.instantiateImageCodecFromBuffer(buffer);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }
}

/// Layout in points. The 1206 × 2622 wall photo is the source coordinate system: [wallScale]
/// turns its pixels into points; the header and the sheet follow the safe area.
class ParcelLockerPickupGeometry {
  ParcelLockerPickupGeometry(this.width, this.height, this.top, this.bottom);
  final double width, height, top, bottom;

  late final wallScale = width / 1206;
  late final wallOriginY = top + 118 - 329 * wallScale;
  late final wall = Rect.fromLTWH(0, wallOriginY, width, 2622 * wallScale);
  late final doorX = 435 * wallScale;
  late final doorY = wallOriginY + 1057 * wallScale;
  late final doorWidth = 336 * wallScale;
  late final doorHeight = 335 * wallScale;
  late final door = Rect.fromLTWH(doorX, doorY, doorWidth, doorHeight);
  late final doorCenterY = doorY + doorHeight / 2;
  late final doorCenterX = doorX + doorWidth / 2;
  late final sheetBottom = height - bottom - 14;
  late final parcelWidth = doorWidth * .8;
  late final parcelHeight = parcelWidth * 523 / 640;
  late final parcelCenterY =
      doorY + doorHeight - parcelHeight / 2 - doorHeight * .07;
  late final thumbnailCenterY = sheetBottom - 300 + 121;

  /// The sheet for pickup-to-receipt progress: 248 points high at 0, 300 at 1.
  Rect sheet(double progress) => Rect.fromLTWH(
    16,
    sheetBottom - 248 - 52 * progress,
    width - 32,
    248 + 52 * progress,
  );

  /// A door point [hinge] points from the hinge at height [y], [thickness] behind the face,
  /// turned [angle] degrees with a 1000-point focal distance.
  Offset project(double angle, double hinge, double y, [double thickness = 0]) {
    final a = angle * math.pi / 180;
    final x = doorX + hinge * math.cos(a) + thickness * math.sin(a);
    final depth = hinge * math.sin(a) - thickness * math.cos(a);
    final k = 1000 / (1000 - depth);
    return Offset(doorX + (x - doorX) * k, doorCenterY + (y - doorCenterY) * k);
  }

  /// The door face's hinge perspective (Swift's `CATransform3D` fields) into [m], column-major.
  void projection(double angle, Float64List m) {
    final a = angle * math.pi / 180;
    final p = math.sin(a) / 1000, c = math.cos(a);
    m.fillRange(0, 16, 0);
    m[0] = c - doorX * p;
    m[1] = -doorCenterY * p;
    m[3] = -p;
    m[5] = 1;
    m[10] = 1;
    m[12] = doorX * (1 - c) + doorX * doorX * p;
    m[13] = doorCenterY * doorX * p;
    m[15] = 1 + doorX * p;
  }
}

/// The painted labels: fonts, tracking, line heights and the Dynamic Type caps of the source.
class ParcelLockerPickupLabels {
  ParcelLockerPickupLabels(double scale) {
    for (final (key, text, face, size, height, tracking, color) in _specs) {
      final cap = key == 'titleA' || key == 'titleB'
          ? 1.2
          : (key == 'eyebrow' || key == 'subA' || key == 'subB'
                ? 1.3
                : double.infinity);
      final k = math.min(scale, cap);
      _texts[key] = text;
      _styles[key] = TextStyle(
        fontFamily: 'ParcelLockerPickup$face',
        fontSize: size * k,
        color: rgb(color),
        letterSpacing: tracking,
        height: height == null ? null : height / size,
        leadingDistribution: TextLeadingDistribution.even,
      );
    }
  }

  static const _light = 0xF4EFE8, _mute = 0xA39A90;
  static const _specs = [
    (
      'eyebrow',
      'NORTHWIND LOCKERS · LOBBY',
      'JetBrainsMonoMedium',
      11.0,
      null,
      1.6,
      _mute,
    ),
    ('titleA', 'Locker 14B', 'ArchivoExtraBold', 36.0, 40.0, -.7, _light),
    (
      'titleB',
      'Enjoy your parcel',
      'ArchivoExtraBold',
      36.0,
      40.0,
      -.7,
      _light,
    ),
    (
      'subA',
      'Middle column, third row · blinking amber',
      'ArchivoMedium',
      15.0,
      20.0,
      0.0,
      _mute,
    ),
    (
      'subB',
      'Locker 14B is closed and free again',
      'ArchivoMedium',
      15.0,
      20.0,
      0.0,
      _mute,
    ),
    (
      'brand',
      'NORTHWIND PARCELS',
      'JetBrainsMonoMedium',
      10.5,
      null,
      1.4,
      _mute,
    ),
    (
      'weight',
      'MEDIUM · 2.4 KG',
      'JetBrainsMonoMedium',
      10.5,
      null,
      1.4,
      _mute,
    ),
    (
      'ready',
      'Your parcel is ready',
      'ArchivoSemiBold',
      22.0,
      28.0,
      0.0,
      _light,
    ),
    (
      'order',
      'Order 48-1173 · picked up by 9 Nov',
      'ArchivoMedium',
      14.0,
      19.0,
      0.0,
      _mute,
    ),
    ('4', '4', 'JetBrainsMonoMedium', 24.0, null, 0.0, _light),
    ('8', '8', 'JetBrainsMonoMedium', 24.0, null, 0.0, _light),
    ('1', '1', 'JetBrainsMonoMedium', 24.0, null, 0.0, _light),
    ('7', '7', 'JetBrainsMonoMedium', 24.0, null, 0.0, _light),
    ('open', 'Open locker', 'ArchivoSemiBold', 17.0, null, 0.0, 0x1B1308),
    ('picked', 'Picked up', 'ArchivoExtraBold', 26.0, null, -.4, _light),
    (
      'closed',
      '6:42 PM · Locker 14B closed',
      'ArchivoMedium',
      14.0,
      19.0,
      0.0,
      _mute,
    ),
    ('item', 'Order 48-1173', 'ArchivoSemiBold', 17.0, null, 0.0, _light),
    (
      'meta',
      '1 parcel · medium · 2.4 kg',
      'ArchivoMedium',
      13.0,
      null,
      0.0,
      _mute,
    ),
    ('done', 'Done', 'ArchivoSemiBold', 16.0, null, 0.0, _light),
  ];

  final _texts = <String, String>{};
  final _styles = <String, TextStyle>{};

  /// The laid-out label (from the shared cache: fetch it again each frame, never keep it).
  TextPainter painter(String key) => textPainter(_texts[key]!, _styles[key]!);

  Size size(String key) => painter(key).size;

  /// The Open button's top, from the sheet's top.
  double get pickupButtonTop => pickupCodeTop + 50 + 18;

  double get pickupTitleTop => 20 + size('brand').height + 12;
  double get pickupSubTop => pickupTitleTop + size('ready').height + 2;
  double get pickupCodeTop => pickupSubTop + size('order').height + 16;

  /// The Done button's top, from the sheet's top.
  double get receiptButtonTop =>
      22 +
      math.max(28.0, size('picked').height) +
      2 +
      size('closed').height +
      18 +
      64 +
      20;
}

/// The drawing passes: the scene (wall, compartment, door, edge, LED, header shade), the frosted
/// sheet's tint, the flying parcel and the text of both sheet faces.
class ParcelLockerPickupArt {
  ParcelLockerPickupArt(this.g, this.labels);
  final ParcelLockerPickupGeometry g;
  final ParcelLockerPickupLabels labels;

  static final _fill = Paint();
  static final _image = Paint()..filterQuality = FilterQuality.medium;
  static final _stroke = Paint()..style = PaintingStyle.stroke;
  static final _blurred = Paint();
  static final _projection = Float64List(16);
  static final _edge = Path();
  static final _tick = Path()
    ..moveTo(-4.5, .4)
    ..lineTo(-1.4, 3.3)
    ..lineTo(4.6, -3.1);

  late final _headerShade = ui.Gradient.linear(
    Offset.zero,
    Offset(0, g.top + 190),
    [rgb(0x0E0D0C, .98), rgb(0x0E0D0C, .82), rgb(0x0E0D0C, 0)],
    [0, .55, 1],
  );
  late final _tube = ui.Gradient.linear(
    Offset(0, g.doorY),
    Offset(0, g.doorY + g.doorHeight * .35),
    [rgb(0xAAC8FF, .22), rgb(0xAAC8FF, 0)],
  );
  late final _cast = ui.Gradient.linear(
    Offset(g.doorX, 0),
    Offset(g.doorX - g.doorWidth * .75, 0),
    [rgb(0, .85), rgb(0, 0)],
  );
  late final _warm = ui.Gradient.linear(g.door.topLeft, g.door.bottomRight, [
    rgb(0xFFAA5A, .55),
    rgb(0xFFAA5A, .05),
  ]);
  late final _inner = ui.Gradient.linear(g.door.topLeft, g.door.bottomRight, [
    rgb(0x3A3E45),
    rgb(0x24272C),
  ]);
  late final _metal = ui.Gradient.linear(
    Offset(0, g.doorY),
    Offset(0, g.doorY + g.doorHeight),
    [rgb(0xA9AEB6), rgb(0x5E636B)],
  );
  late final _rim = ui.Gradient.linear(
    Offset(0, g.sheetBottom - 300),
    Offset(0, g.sheetBottom),
    [rgb(0xFFFFFF, .22), rgb(0xFFFFFF, .05)],
  );

  static void _drawImage(
    Canvas canvas,
    ui.Image image,
    Rect rect,
    Paint paint,
  ) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      rect,
      paint,
    );
  }

  /// A cached blurred rounded-rectangle mask in Swift: a rounded rect with a Gaussian [sigma].
  static void _blurredShape(
    Canvas canvas,
    Rect rect,
    double radius,
    double sigma,
    Color color, {
    BlendMode blend = BlendMode.srcOver,
  }) {
    _blurred
      ..color = color
      ..blendMode = blend
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      _blurred,
    );
  }

  /// A label's text box with its top-left (or top-centre) at ([x], [y]).
  void label(
    Canvas canvas,
    String key,
    double x,
    double y, [
    bool centered = false,
  ]) {
    final painter = labels.painter(key);
    painter.paint(canvas, Offset(x - (centered ? painter.width / 2 : 0), y));
  }

  static double _ledAlpha(ParcelLockerPickupPose pose, double time) {
    if (pose.led == 2) return 0;
    if (pose.led == 1) return 1;
    final s = math.sin(math.pi * (time % 2) / 2);
    return .25 + .75 * s * s;
  }

  /// The whole scene behind the sheet; drawn twice, once sharp and once inside the frost.
  void scene(Canvas canvas, ParcelLockerPickupPose pose, double time) {
    final wall = ParcelLockerPickupResources.wall;
    final compartment = ParcelLockerPickupResources.compartment;
    final parcel = ParcelLockerPickupResources.parcel;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, g.width, g.height),
      _fill..color = rgb(0x141312),
    );
    if (wall == null || compartment == null || parcel == null) return;
    _image.color = rgb(0xFFFFFF);
    _drawImage(canvas, wall, g.wall, _image);

    // Inside the compartment.
    canvas
      ..save()
      ..clipRect(g.door);
    _drawImage(canvas, compartment, g.door, _image);
    final darkness = 1 - .82 * pose.light;
    canvas.drawRect(g.door, _fill..color = rgb(0x05060A, darkness));
    if (pose.parcel < .02) {
      _blurredShape(
        canvas,
        Rect.fromLTWH(
          g.doorCenterX - g.parcelWidth * .46,
          g.parcelCenterY + g.parcelHeight * .36,
          g.parcelWidth * .92,
          g.parcelHeight * .2,
        ),
        g.parcelHeight * .1,
        6,
        rgb(0, .5 * (1 - _M.smooth(0, .25, pose.parcel))),
      );
      final rect = Rect.fromCenter(
        center: Offset(g.doorCenterX, g.parcelCenterY),
        width: g.parcelWidth,
        height: g.parcelHeight,
      );
      _drawImage(canvas, parcel, rect, _image);
      canvas.drawRect(rect, _fill);
    }
    if (pose.light > 0) {
      _fill
        ..shader = _tube
        ..color = rgb(0xFFFFFF, pose.light)
        ..blendMode = BlendMode.plus;
      canvas.drawRect(
        Rect.fromLTWH(g.doorX, g.doorY, g.doorWidth, g.doorHeight * .35),
        _fill,
      );
      _fill
        ..shader = null
        ..blendMode = BlendMode.srcOver;
    }
    canvas.restore();

    final a = pose.angle * math.pi / 180, sine = math.sin(a);
    final spill = pose.light * math.min(1, sine * 1.4) * .5;
    if (spill > 0) {
      _blurredShape(
        canvas,
        Rect.fromLTWH(
          g.doorX - 26,
          g.doorY - 18,
          g.doorWidth + 52,
          g.doorHeight + 52,
        ),
        20,
        26,
        rgb(0xB9CDFF, .55 * spill),
        blend: BlendMode.plus,
      );
    }
    _stroke
      ..color = rgb(0, .55)
      ..strokeWidth = 2;
    canvas.drawRect(g.door, _stroke);
    if (sine > 0) {
      _fill
        ..shader = _cast
        ..color = rgb(0xFFFFFF, sine * .45);
      canvas.drawRect(
        Rect.fromLTWH(
          g.doorX - g.doorWidth * .75,
          g.doorY - 4,
          g.doorWidth * .75,
          g.doorHeight + 8,
        ),
        _fill,
      );
      _fill.shader = null;
    }

    // The door face, turned on its hinge.
    g.projection(pose.angle, _projection);
    canvas
      ..save()
      ..transform(_projection);
    if (a <= math.pi / 2) {
      canvas.clipRect(g.door);
      _drawImage(canvas, wall, g.wall, _image);
      canvas.drawRect(g.door, _fill..color = rgb(0, math.min(.4, .3 * sine)));
      if (sine > 0) {
        _fill
          ..shader = _warm
          ..color = rgb(0xFFFFFF, sine * .45)
          ..blendMode = BlendMode.plus;
        canvas.drawRect(g.door, _fill);
        _fill
          ..shader = null
          ..blendMode = BlendMode.srcOver;
      }
    } else {
      _fill
        ..shader = _inner
        ..color = rgb(0);
      canvas.drawRect(g.door, _fill);
      _fill.shader = null;
      canvas.drawRect(
        Rect.fromLTWH(
          g.doorX + g.doorWidth * .08,
          g.doorY + g.doorHeight * .36,
          g.doorWidth * .16,
          g.doorHeight * .28,
        ),
        _fill..color = rgb(0x15171A),
      );
      _fill
        ..color = rgb(0xB9CDFF, .16 * pose.light)
        ..blendMode = BlendMode.plus;
      canvas.drawRect(g.door, _fill);
      _fill.blendMode = BlendMode.srcOver;
    }
    canvas.restore();

    // The door's 5-point metal edge between the projected front and back corners.
    final edge = math.min(1.0, sine * 3);
    if (edge > 0) {
      final p0 = g.project(pose.angle, g.doorWidth, g.doorY);
      final p1 = g.project(pose.angle, g.doorWidth, g.doorY, 5);
      final p2 = g.project(pose.angle, g.doorWidth, g.doorY + g.doorHeight, 5);
      final p3 = g.project(pose.angle, g.doorWidth, g.doorY + g.doorHeight);
      _edge
        ..reset()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
      _fill
        ..shader = _metal
        ..color = rgb(0xFFFFFF, edge);
      canvas.drawPath(_edge, _fill);
      _fill.shader = null;
    }

    // The LED: an additive halo, then the sharp bulb.
    final led = g.project(
      pose.angle,
      306 * g.wallScale,
      g.doorY + 35 * g.wallScale,
    );
    final alpha = _ledAlpha(pose, time);
    final color = pose.led == 1 ? 0x5BE39A : 0xFFB25E;
    if (alpha > 0) {
      _blurredShape(
        canvas,
        Rect.fromCenter(center: led, width: 14, height: 14),
        7,
        6,
        rgb(color, alpha * .8),
        blend: BlendMode.plus,
      );
      canvas.drawCircle(led, 2.4, _fill..color = rgb(color, alpha));
    }

    // The header's shade.
    _fill
      ..shader = _headerShade
      ..color = rgb(0);
    canvas.drawRect(Rect.fromLTWH(0, 0, g.width, g.top + 190), _fill);
    _fill.shader = null;
  }

  /// The sheet's tint and its gradient hairline, over the frosted scene.
  void panel(Canvas canvas, RSuperellipse shape) {
    canvas.drawRSuperellipse(shape, _fill..color = rgb(0x161413, .62));
    _stroke
      ..shader = _rim
      ..color = rgb(0)
      ..strokeWidth = 1;
    canvas.drawRSuperellipse(shape, _stroke);
    _stroke.shader = null;
  }

  /// The parcel's flight to the receipt, the header and both sheet faces.
  void overlay(Canvas canvas, ParcelLockerPickupPose pose) {
    final parcel = ParcelLockerPickupResources.parcel;
    if (pose.parcel >= .02 && parcel != null) {
      final lift = _M.smooth(0, .35, pose.parcel);
      final fly = _M.smooth(.3, 1, pose.parcel);
      final liftedY = g.parcelCenterY - 10 * lift;
      final liftedScale = 1 + .32 * lift;
      final controlX = (g.doorCenterX + 70) / 2 - 40;
      final controlY = math.min(liftedY, g.thumbnailCenterY) - 30;
      final u = 1 - fly;
      final x = u * u * g.doorCenterX + 2 * u * fly * controlX + fly * fly * 70;
      final y =
          u * u * liftedY +
          2 * u * fly * controlY +
          fly * fly * g.thumbnailCenterY;
      final scale =
          liftedScale + (64 * .92 / g.parcelWidth - liftedScale) * fly;
      _image.color = rgb(0xFFFFFF, 1 - pose.fold);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(-.12 * math.sin(math.pi * fly))
        ..scale(scale);
      _drawImage(
        canvas,
        parcel,
        Rect.fromCenter(
          center: Offset.zero,
          width: g.parcelWidth,
          height: g.parcelHeight,
        ),
        _image,
      );
      canvas.restore();
      _image.color = rgb(0xFFFFFF);
    }
    _header(canvas, pose);
    _content(canvas, pose);
  }

  void _header(Canvas canvas, ParcelLockerPickupPose pose) {
    final y = g.top + 14;
    label(canvas, 'eyebrow', 24, y);
    final headingY = y + labels.size('eyebrow').height + 10;
    final band = Rect.fromLTWH(0, headingY - 8, g.width, 90);
    paintGroup(canvas, band, 1 - _M.smooth(.3, .7, pose.sheet), () {
      label(canvas, 'titleA', 24, headingY);
      label(canvas, 'subA', 24, headingY + labels.size('titleA').height + 4);
    });
    paintGroup(canvas, band, _M.smooth(.5, .9, pose.sheet), () {
      label(canvas, 'titleB', 24, headingY);
      label(canvas, 'subB', 24, headingY + labels.size('titleB').height + 4);
    });
  }

  void _content(Canvas canvas, ParcelLockerPickupPose pose) {
    final rect = g.sheet(pose.sheet);
    const x = 38.0;
    final width = g.width - 76;
    canvas
      ..save()
      ..clipRect(rect);
    final pickupFade = _M.smooth(0, .45, pose.sheet);
    final receiptFade = _M.smooth(.45, 1, pose.sheet);

    paintGroup(canvas, rect, 1 - pickupFade, () {
      canvas
        ..save()
        ..translate(0, rect.top - 12 * pickupFade);
      label(canvas, 'brand', x, 20);
      label(canvas, 'weight', g.width - 38 - labels.size('weight').width, 20);
      final titleY = labels.pickupTitleTop;
      final subY = labels.pickupSubTop;
      final codeY = labels.pickupCodeTop;
      final buttonY = labels.pickupButtonTop;
      label(canvas, 'ready', x, titleY);
      label(canvas, 'order', x, subY);
      const digits = ['4', '8', '1', '7'];
      for (var i = 0; i < 4; i++) {
        final light = math.min(1.0, math.max(0.0, pose.digits - i));
        final dx = x + i * 64;
        final dy = codeY - 8 * light * (1 - light);
        final cell = Rect.fromLTWH(dx, dy, 54, 50);
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(cell, const Radius.circular(14)),
          _fill..color = rgb(0xFFB25E, .06 + .16 * light),
        );
        _stroke
          ..color = rgb(0xFFB25E, .18 + .62 * light)
          ..strokeWidth = 1;
        canvas.drawRSuperellipse(
          RSuperellipse.fromRectAndRadius(
            cell.deflate(.5),
            const Radius.circular(13.5),
          ),
          _stroke,
        );
        label(
          canvas,
          digits[i],
          dx + 27,
          dy + (50 - labels.size(digits[i]).height) / 2,
          true,
        );
      }
      // The press scales the wrapper that includes the button's 18-point top margin.
      paintAbout(
        canvas,
        Offset(g.width / 2, codeY + 50 + 35),
        scale: 1 - .035 * pose.press,
        () {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, buttonY, width, 52),
              const Radius.circular(26),
            ),
            _fill..color = rgb(0xFFB25E),
          );
          label(
            canvas,
            'open',
            g.width / 2,
            buttonY + (52 - labels.size('open').height) / 2,
            true,
          );
        },
      );
      canvas.restore();
    });

    paintGroup(canvas, rect, receiptFade, () {
      canvas
        ..save()
        ..translate(0, rect.top + 14 * (1 - receiptFade));
      final picked = labels.size('picked').height;
      final row = math.max(28.0, picked);
      final check = _M.smooth(.55, 1, pose.sheet);
      if (check > 0) {
        canvas
          ..save()
          ..translate(x + 14, 22 + row / 2)
          ..scale(.6 + .4 * check);
        canvas.drawCircle(Offset.zero, 14, _fill..color = rgb(0x5BE39A, check));
        _stroke
          ..color = rgb(0x0E1A13, check)
          ..strokeWidth = 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round;
        canvas.drawPath(_tick, _stroke);
        _stroke
          ..strokeCap = StrokeCap.butt
          ..strokeJoin = StrokeJoin.miter;
        canvas.restore();
      }
      label(canvas, 'picked', x + 38, 22 + (row - picked) / 2);
      final subtitleY = 22 + row + 2;
      final itemY = subtitleY + labels.size('closed').height + 18;
      label(canvas, 'closed', x, subtitleY);
      final thumb = Rect.fromLTWH(x, itemY, 64, 64);
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(thumb, const Radius.circular(16)),
        _fill..color = rgb(0xFFFFFF, .06),
      );
      _stroke
        ..color = rgb(0xFFFFFF, .1)
        ..strokeWidth = 1;
      canvas.drawRSuperellipse(
        RSuperellipse.fromRectAndRadius(
          thumb.deflate(.5),
          const Radius.circular(15.5),
        ),
        _stroke,
      );
      final itemH = labels.size('item').height,
          metaH = labels.size('meta').height;
      final itemTop = itemY + (64 - itemH - metaH - 3) / 2;
      label(canvas, 'item', x + 78, itemTop);
      label(canvas, 'meta', x + 78, itemTop + itemH + 3);
      final doneY = itemY + 64 + 20;
      final ghost = Rect.fromLTWH(x, doneY, width, 50);
      canvas.drawRRect(
        RRect.fromRectAndRadius(ghost, const Radius.circular(25)),
        _fill..color = rgb(0xFFFFFF, .1),
      );
      _stroke.color = rgb(0xFFFFFF, .16);
      canvas.drawRRect(
        RRect.fromRectAndRadius(ghost.deflate(.5), const Radius.circular(24.5)),
        _stroke,
      );
      label(
        canvas,
        'done',
        g.width / 2,
        doneY + (50 - labels.size('done').height) / 2,
        true,
      );
      canvas.restore();
    });
    canvas.restore();
  }
}
