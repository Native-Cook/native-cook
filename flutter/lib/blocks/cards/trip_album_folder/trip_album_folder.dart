import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = TripAlbumFolderMotion;

const _dir = 'lib/blocks/cards/trip_album_folder';
const _bake = 3.0;

/// The bordered photo card around its centre, with its shadow.
const _cardBox = Rect.fromLTRB(-64, -78, 64, 84);
const _deg = math.pi / 180;

/// The photos (bundled crops of the Swift build's Unsplash addresses), baked once into bordered
/// cards with their shadow, keyed by the source's photo id.
abstract final class TripAlbumFolderResources {
  static final cards = <String, ui.Image>{};
  static Future<void>? _loading;
  static bool ready = false;
  static Future<void> load() => _loading ??= _load();
  static Future<void> _load() async {
    for (final album in TripAlbumFolderAlbum.samples) {
      for (final photo in album.photos) {
        final data = await rootBundle.load('$_dir/assets/${photo.id}.jpg');
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        cards[photo.id] = _bakeCard(image, photo.tint);
        image.dispose();
      }
    }
    ready = true;
  }

  static ui.Image _bakeCard(ui.Image? photo, int tint) {
    final recorder = ui.PictureRecorder();
    final c = Canvas(recorder)
      ..scale(_bake)
      ..translate(-_cardBox.left, -_cardBox.top);
    const w = _M.photoW, h = _M.photoH, b = _M.photoBorder;
    final outer = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-w / 2, -h / 2, w, h),
      const Radius.circular(_M.photoRadius),
    );
    c
      ..drawRRect(
        outer.shift(const Offset(0, 4)),
        Paint()
          ..color = rgb(0x000000, .16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5),
      )
      ..drawRRect(outer, Paint()..color = rgb(0xffffff));
    const inner = Rect.fromLTWH(-w / 2 + b, -h / 2 + b, w - 2 * b, h - 2 * b);
    c
      ..save()
      ..clipRRect(
        RRect.fromRectAndRadius(
          inner,
          const Radius.circular(_M.photoRadius - b),
        ),
      )
      ..drawRect(inner, Paint()..color = rgb(tint));
    if (photo != null) {
      // scaledToFill: cover the inner rect, centred.
      final pw = photo.width.toDouble(), ph = photo.height.toDouble();
      final k = math.max(inner.width / pw, inner.height / ph);
      final dst = Rect.fromCenter(
        center: inner.center,
        width: pw * k,
        height: ph * k,
      );
      c.drawImageRect(
        photo,
        Rect.fromLTWH(0, 0, pw, ph),
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    c.restore();
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      (_cardBox.width * _bake).round(),
      (_cardBox.height * _bake).round(),
    );
    picture.dispose();
    return image;
  }
}

/// A photo album shown as a folder: four bordered photos stick out behind a frosted front that
/// carries two stickers, with the album's name and photo count underneath. While it is pressed the
/// folder grows, the photos rise and fan out and the stickers lift; a quick tap drops the photos into
/// the folder and brings up the next album's.
class TripAlbumFolder extends StatefulWidget {
  const TripAlbumFolder({
    super.key,
    this.albums = TripAlbumFolderAlbum.samples,
    this.unit = 'photos',
    this.autoPlay = true,
    this.onSelect,
    this.previewTime,
  });

  /// The albums a tap flips through, in order.
  final List<TripAlbumFolderAlbum> albums;

  /// The word after the count in the pill.
  final String unit;

  /// Presses, releases and taps by itself, flipping through the albums and back to the first.
  final bool autoPlay;

  /// Called with the index of the album a tap flipped to.
  final ValueChanged<int>? onSelect;

  /// Freezes the self-playing loop at this time (seconds, taken `% loop`).
  final double? previewTime;

  @override
  State<TripAlbumFolder> createState() => _TripAlbumFolderState();
}

class _TripAlbumFolderState extends State<TripAlbumFolder>
    with SingleTickerProviderStateMixin, EngineClock {
  final frame = TripAlbumFolderFrame();
  final _repaint = ValueNotifier(0);
  late final _painter = _TripAlbumFolderPainter(this, _repaint);
  Size _size = Size.zero;

  /// True while the script drives the model on the loop's clock.
  bool _scripted = false;
  double _autoStart = 0, _lastTouch = 0, _resumeAt = 0;
  bool _waiting = false;
  int? _pointer;
  double _downAt = 0;
  Offset _downPos = Offset.zero;
  int _shown = 0;

  int get _count => widget.albums.length;
  bool get _auto =>
      widget.autoPlay &&
      !reducedMotion &&
      _count > 1 &&
      widget.previewTime == null;

  @override
  void initState() {
    super.initState();
    _reset();
    if (!TripAlbumFolderResources.ready) {
      TripAlbumFolderResources.load().then((_) {
        if (mounted) _repaint.value++;
      });
    }
  }

  void _reset() {
    final p = widget.previewTime;
    frame.reduced = reducedMotion;
    if (p != null) {
      _scriptAt(p % _M.loop);
    } else if (_auto) {
      _scripted = true;
      _autoStart = now;
      _scriptAt(0);
    } else {
      _scripted = false;
      frame.model.reset();
      frame.t = now;
      frame.press = 0;
    }
    _waiting = false;
    _pointer = null;
    _shown = frame.model.to;
  }

  void _scriptAt(double t) {
    frame.model.scripted(t, math.max(1, _count));
    frame.t = t;
    frame.press = reducedMotion ? 0 : frame.model.press(t);
  }

  @override
  void didUpdateWidget(TripAlbumFolder old) {
    super.didUpdateWidget(old);
    if (old.previewTime != widget.previewTime ||
        old.autoPlay != widget.autoPlay ||
        old.albums.length != widget.albums.length) {
      _reset();
      _repaint.value++;
    }
    wake();
  }

  @override
  void onReducedMotion(bool reduced) {
    _reset();
    _repaint.value++;
  }

  @override
  bool get moving {
    if (widget.previewTime != null) return false;
    if (_auto || _pointer != null) return true;
    final m = frame.model;
    return !m.pressSettled(now) || now - m.flipStart < _M.flipSettled;
  }

  @override
  void onTick(double now, double dt) {
    if (widget.previewTime != null) return;
    final m = frame.model;
    if (_scripted) {
      _scriptAt((now - _autoStart) % _M.loop);
    } else {
      if (_auto && _pointer == null) {
        // A touch took over: wait, go back to the first album, then the script restarts.
        if (!_waiting && now >= _lastTouch + _M.resumeAfter) {
          _waiting = true;
          _resumeAt = _lastTouch + _M.resumeAfter;
          if (m.to != 0) {
            m.flip(0, _resumeAt);
            _resumeAt += _M.flipTime;
          }
        }
        if (_waiting && now >= _resumeAt) {
          _scripted = true;
          _autoStart = _resumeAt;
          _scriptAt((now - _autoStart) % _M.loop);
        }
      }
      if (!_scripted) {
        frame.t = now;
        frame.press = reducedMotion ? 0 : m.press(now);
      }
    }
    frame.reduced = reducedMotion;
    if (frame.model.to != _shown && mounted) {
      setState(() => _shown = frame.model.to);
    }
    _repaint.value++;
  }

  /// The finger takes the folder over from the script, from the frame it shows.
  void _takeOver() {
    if (_scripted) {
      frame.model.shift(now - frame.t);
      _scripted = false;
    }
    _waiting = false;
    frame.t = now;
  }

  Offset get _origin =>
      Offset((_size.width - _M.width) / 2, (_size.height - _M.height) / 2);

  bool _hits(Offset local) {
    final p = local - _origin;
    return p.dx >= 0 &&
        p.dx <= _M.width &&
        p.dy >= 0 &&
        p.dy <= _M.folderY + _M.folderH;
  }

  void _down(PointerDownEvent e) {
    if (widget.previewTime != null ||
        _pointer != null ||
        !_hits(e.localPosition)) {
      return;
    }
    _pointer = e.pointer;
    _downAt = now;
    _downPos = e.position;
    _takeOver();
    frame.model.setPress(1, now);
    HapticFeedback.lightImpact();
    wake();
    _repaint.value++;
  }

  void _up(PointerEvent e, {required bool ended}) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    _lastTouch = now;
    frame.model.setPress(0, now);
    // The ticker runs while a finger is down, so the clock measures the hold.
    final held = now - _downAt;
    final moved = e.position - _downPos;
    // A press that ends at once, where it began, is a tap: on to the next album.
    if (ended && held < _M.tapWindow && moved.dx.abs() + moved.dy.abs() < 20) {
      _advance();
    }
    wake();
    _repaint.value++;
  }

  void _advance() {
    final m = frame.model;
    if (_count < 2 || now - m.flipStart < _M.flipTime) return;
    final next = (m.to + 1) % _count;
    m.flip(next, now);
    HapticFeedback.selectionClick();
    final onSelect = widget.onSelect;
    if (onSelect != null) scheduleMicrotask(() => onSelect(next));
    if (mounted) setState(() => _shown = next);
  }

  void _semanticTap() {
    if (widget.previewTime != null) return;
    _takeOver();
    _lastTouch = now;
    _advance();
    wake();
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final album = widget.albums[_shown.clamp(0, _count - 1)];
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final o = _origin;
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: _down,
          onPointerUp: (e) => _up(e, ended: true),
          onPointerCancel: (e) => _up(e, ended: false),
          child: Stack(
            children: [
              Positioned.fill(
                child: ExcludeSemantics(child: CustomPaint(painter: _painter)),
              ),
              Positioned(
                left: o.dx,
                top: o.dy,
                width: _M.width,
                height: _M.folderY + _M.folderH,
                child: Semantics(
                  button: true,
                  label: '${album.title}, ${album.count} ${widget.unit}',
                  hint: 'Shows the next album',
                  onTap: _semanticTap,
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TripAlbumFolderPainter extends CustomPainter {
  _TripAlbumFolderPainter(this.s, Listenable repaint) : super(repaint: repaint);

  final _TripAlbumFolderState s;

  @override
  void paint(Canvas canvas, Size size) {
    final f = s.frame, albums = s.widget.albums;
    canvas
      ..save()
      ..translate((size.width - _M.width) / 2, (size.height - _M.height) / 2);

    // The photos, behind the front.
    final cards = TripAlbumFolderResources.cards;
    final cardPaint = Paint()..filterQuality = FilterQuality.medium;
    final src = Rect.fromLTWH(
      0,
      0,
      _cardBox.width * _bake,
      _cardBox.height * _bake,
    );
    for (var a = 0; a < albums.length; a++) {
      final role = f.model.role(a);
      if (role == TripAlbumFolderRole.hidden) continue;
      final fade = f.fade(role);
      if (fade <= .001) continue;
      cardPaint.color = Color.fromRGBO(0, 0, 0, fade);
      for (final i in _M.drawOrder) {
        if (i >= albums[a].photos.length) continue;
        final card = cards[albums[a].photos[i].id];
        final pose = f.photoPose(i, f.rise(role, i));
        canvas
          ..save()
          ..translate(pose.x, pose.y)
          ..rotate(pose.rotation * _deg)
          ..scale(pose.scale);
        if (card != null) {
          canvas.drawImageRect(card, src, _cardBox, cardPaint);
        } else {
          _drawPlainCard(canvas, albums[a].photos[i].tint, fade);
        }
        canvas.restore();
      }
    }

    _drawFront(canvas, f, albums);
    _drawText(canvas, f, albums);
    canvas.restore();
  }

  void _drawPlainCard(Canvas canvas, int tint, double fade) {
    const w = _M.photoW, h = _M.photoH, b = _M.photoBorder;
    canvas
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-w / 2, -h / 2, w, h),
          const Radius.circular(_M.photoRadius),
        ),
        Paint()..color = rgb(0xffffff, fade),
      )
      ..drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-w / 2 + b, -h / 2 + b, w - 2 * b, h - 2 * b),
          const Radius.circular(_M.photoRadius - b),
        ),
        Paint()..color = rgb(tint, fade),
      );
  }

  /// The folder's front with everything on it: shadow, panel, the photos' smudges, embossed lines,
  /// stickers.
  void _drawFront(
    Canvas canvas,
    TripAlbumFolderFrame f,
    List<TripAlbumFolderAlbum> albums,
  ) {
    final press = f.press, grow = 1 + _M.folderGrow * press;
    const w = _M.folderW, h = _M.folderH;
    canvas
      ..save()
      ..translate(_M.folderX + w / 2, _M.folderY + h / 2)
      ..scale(grow)
      ..translate(-w / 2, -h / 2)
      ..drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(16, 44 + 8 * press, w - 32, h - 40),
          const Radius.circular(16),
        ),
        Paint()
          ..color = rgb(0x000000, .13 + .05 * press)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawPath(
        tripAlbumFolderFront,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h), [
            rgb(0xf0f0f2),
            rgb(0xf8f8f9),
          ]),
      );

    canvas
      ..save()
      ..clipPath(tripAlbumFolderFront);
    // The front is frosted: each photo behind it shows through as a soft smudge of its colour.
    final smudge = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    final photo = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-_M.photoW / 2, -_M.photoH / 2, _M.photoW, _M.photoH),
      const Radius.circular(_M.photoRadius),
    );
    for (var a = 0; a < albums.length; a++) {
      final role = f.model.role(a);
      if (role == TripAlbumFolderRole.hidden) continue;
      final fade = f.fade(role);
      final photos = albums[a].photos;
      for (var i = 0; i < math.min(photos.length, _M.rest.length); i++) {
        final up = f.rise(role, i);
        final alpha = _M.smudge * clamp01(up) * fade;
        if (alpha <= .001) continue;
        final pose = f.photoPose(i, up);
        smudge.color = rgb(photos[i].tint, alpha);
        canvas
          ..save()
          ..translate(pose.x - _M.folderX, pose.y - _M.folderY)
          ..rotate(pose.rotation * _deg)
          ..drawRRect(photo, smudge)
          ..restore();
      }
    }
    // Two embossed lines: a dark hairline with a light one under it.
    final dark = Paint()..color = rgb(0x000000, .055);
    final light = Paint()..color = rgb(0xffffff, .9);
    for (final y in _M.lines) {
      canvas
        ..drawRect(Rect.fromLTWH(20, y, w - 40, 1), dark)
        ..drawRect(Rect.fromLTWH(20, y + 1, w - 40, 1), light);
    }
    // Half of this stroke is clipped away, which leaves a bright rim just inside the edge.
    canvas
      ..drawPath(
        tripAlbumFolderFront,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = rgb(0xffffff, .95),
      )
      ..restore()
      ..drawPath(
        tripAlbumFolderFront,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..color = rgb(0x000000, .07),
      );

    for (var a = 0; a < albums.length; a++) {
      final role = f.model.role(a);
      if (role == TripAlbumFolderRole.hidden) continue;
      _sticker(canvas, 0, f.sticker(role, 0), press, () {
        _drawStamp(canvas, albums[a].flag, press);
      });
      _sticker(canvas, 1, f.sticker(role, 1), press, () {
        _drawEmblem(
          canvas,
          albums[a].emblem == TripAlbumFolderEmblem.gate
              ? tripAlbumFolderGate
              : tripAlbumFolderPeak,
          press,
        );
      });
    }
    canvas.restore();
  }

  /// [draw] moved to where sticker [slot] sits: it lifts, turns and grows with `press`.
  void _sticker(
    Canvas canvas,
    int slot,
    (double, double) look,
    double press,
    void Function() draw,
  ) {
    final (scale, opacity) = look;
    if (opacity <= .001) return;
    final place = _M.stickers[slot];
    canvas
      ..save()
      ..translate(place.x + place.dx * press, place.y + place.dy * press)
      ..rotate((place.r + place.dr * press) * _deg)
      ..scale(scale * (1 + _M.stickerGrow * press));
    paintGroup(canvas, const Rect.fromLTRB(-40, -40, 40, 44), opacity, draw);
    canvas.restore();
  }

  void _drawStamp(Canvas canvas, TripAlbumFolderFlag flag, double press) {
    // The shadow stays on the folder while the sticker lifts, so it slides out from under it.
    canvas
      ..drawPath(
        tripAlbumFolderStamp.shift(Offset(0, 1.5 + 5 * press)),
        Paint()
          ..color = rgb(0x000000, .2)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
      )
      ..drawPath(tripAlbumFolderStamp, Paint()..color = rgb(0xffffff));
    const field = Rect.fromLTWH(-20, -18, 40, 36);
    canvas
      ..save()
      ..clipRect(field);
    switch (flag) {
      case TripAlbumFolderFlag.disc:
        canvas
          ..drawRect(field, Paint()..color = rgb(0xf7f7f8))
          ..drawOval(
            const Rect.fromLTWH(-9.5, -9.5, 19, 19),
            Paint()..color = rgb(0xe5383b),
          );
      case TripAlbumFolderFlag.cross:
        final white = Paint()..color = rgb(0xffffff);
        final red = Paint()..color = rgb(0xd72f34);
        canvas
          ..drawRect(field, Paint()..color = rgb(0x2b5ba8))
          ..drawRect(const Rect.fromLTWH(-9.5, -18, 8, 36), white)
          ..drawRect(const Rect.fromLTWH(-20, -4, 40, 8), white)
          ..drawRect(const Rect.fromLTWH(-7.3, -18, 3.6, 36), red)
          ..drawRect(const Rect.fromLTWH(-20, -1.8, 40, 3.6), red);
    }
    canvas
      ..restore()
      ..drawRect(
        field,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .5
          ..color = rgb(0x000000, .1),
      );
  }

  void _drawEmblem(Canvas canvas, TripAlbumFolderEmblemArt art, double press) {
    // The art is drawn in a 60 × 56 box; its white backing is the outline grown by a round 4.5 pt.
    canvas
      ..save()
      ..translate(-30, -28)
      ..saveLayer(
        const Rect.fromLTRB(-10, -10, 70, 72),
        Paint()
          ..color = rgb(0x000000, .2)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: 1.5,
            sigmaY: 1.5,
            tileMode: TileMode.decal,
          ),
      )
      ..translate(0, 1.5 + 5 * press);
    _backing(canvas, art.outline, rgb(0x000000));
    canvas.restore();
    _backing(canvas, art.outline, rgb(0xffffff));
    final paint = Paint();
    for (final (path, color) in art.layers) {
      canvas.drawPath(path, paint..color = rgb(color));
    }
    canvas.restore();
  }

  void _backing(Canvas canvas, Path outline, Color color) {
    canvas
      ..drawPath(outline, Paint()..color = color)
      ..drawPath(
        outline,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9
          ..strokeJoin = StrokeJoin.round,
      );
  }

  void _drawText(
    Canvas canvas,
    TripAlbumFolderFrame f,
    List<TripAlbumFolderAlbum> albums,
  ) {
    final titleStyle = typeStyle(
      24,
      rgb(0x1c1c1e),
      weight: FontWeight.w500,
      kerning: -.3,
    );
    final countStyle = typeStyle(17, rgb(0x8a8a8f), tabular: true);
    final pill = Paint()..color = rgb(0xe9e9eb);
    const cx = _M.width / 2;
    for (var a = 0; a < albums.length; a++) {
      final role = f.model.role(a);
      if (role == TripAlbumFolderRole.hidden) continue;
      final shown = f.textOpacity(role);
      if (shown <= .001) continue;
      final top = _M.textY + (f.reduced ? 0 : (1 - shown) * _M.textShift);
      final title = textPainter(albums[a].title, titleStyle, maxLines: 1);
      final count = textPainter(
        '${albums[a].count} ${s.widget.unit}',
        countStyle,
        maxLines: 1,
      );
      final pillW = count.width + 30;
      paintGroup(canvas, Rect.fromLTWH(0, top - 4, _M.width, 84), shown, () {
        title.paint(
          canvas,
          Offset(cx - title.width / 2, top + (30 - title.height) / 2),
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - pillW / 2, top + 41, pillW, 34),
            const Radius.circular(17),
          ),
          pill,
        );
        count.paint(
          canvas,
          Offset(cx - count.width / 2, top + 41 + (34 - count.height) / 2),
        );
      });
    }
  }

  @override
  bool shouldRepaint(_TripAlbumFolderPainter old) => old.s != s;
}
