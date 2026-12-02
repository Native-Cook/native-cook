import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

// Shadows, text, icons, buttons and covers shared by the screens (FolioFeatureLibraryControls.swift,
// FolioFeatureLibraryText.swift).

/// The block's pictures, decoded once before the first frame that shows them.
abstract final class FolioFeatureLibraryResources {
  static const _dir = 'lib/blocks/dashboards/folio_feature_library/assets';
  static const _names = [
    'glass-book-blue',
    'orb-book-green',
    'glass-lens-neutral',
    'glass-lens-green',
    'glass-globe',
    'glass-portrait',
    'orb-recipe',
    'cover-everything',
    'author',
    'avatar-1',
    'avatar-2',
    'avatar-3',
    'icon-1',
    'icon-2',
    'icon-3',
    'icon-4',
    'icon-5',
    'icon-6',
    'icon-7',
    'icon-8',
  ];
  static final images = <String, ui.Image>{};
  static Future<void>? _loading;

  /// The two the Swift version keeps as PNG (FolioFeatureLibraryData.swift `pngNames`).
  static const _png = {'glass-globe', 'glass-portrait'};

  static bool get ready => images.length == _names.length;

  /// Whether a load has been asked for.
  static bool get started => _loading != null;

  static Future<void> load() {
    if (ready) return Future.value();
    return _loading ??= _load();
  }

  static Future<void> _load() async {
    for (final name in _names) {
      final ext = _png.contains(name) ? 'png' : 'webp';
      final data = await rootBundle.load('$_dir/$name.$ext');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      images[name] = (await codec.getNextFrame()).image;
    }
  }
}

/// A picture of the block, or nothing while it loads.
class FflImage extends StatelessWidget {
  const FflImage(
    this.name,
    this.width,
    this.height, {
    super.key,
    this.fit = BoxFit.contain,
    this.opacity = 1,
  });
  final String name;
  final double width, height, opacity;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final image = FolioFeatureLibraryResources.images[name];
    if (image == null || opacity <= 0)
      return SizedBox(width: width, height: height);
    final raw = RawImage(
      image: image,
      width: width,
      height: height,
      fit: fit,
      filterQuality: FilterQuality.medium,
    );
    // Not RawImage.opacity: RenderImage does not repaint when that changes, so a fade stays at
    // its first frame's opacity.
    return opacity < 1 ? Opacity(opacity: opacity, child: raw) : raw;
  }
}

// MARK: - text

enum FflFace { system, georgia, georgiaBold, georgiaItalic, menlo }

/// One React Native text style at the user's text size ([factor]).
TextStyle fflText(
  double size,
  int color, {
  FontWeight weight = FontWeight.w400,
  double? lineHeight,
  double tracking = 0,
  FflFace face = FflFace.system,
  double factor = 1,
  double alpha = 1,
}) {
  final points = size * factor;
  final ink = rgb(color, alpha);
  switch (face) {
    case FflFace.system:
      return typeStyle(
        points,
        ink,
        weight: weight,
        lineHeight: lineHeight == null ? null : lineHeight * factor,
        kerning: tracking,
      );
    case FflFace.menlo:
      return typeStyle(
        points,
        ink,
        family: 'Menlo',
        lineHeight: lineHeight == null ? null : lineHeight * factor,
        kerning: tracking,
      ).copyWith(fontFamilyFallback: const ['Courier New', 'monospace']);
    case FflFace.georgia:
    case FflFace.georgiaBold:
    case FflFace.georgiaItalic:
      return typeStyle(
        points,
        ink,
        family: 'Georgia',
        weight: face == FflFace.georgiaBold ? FontWeight.w700 : FontWeight.w400,
        lineHeight: lineHeight == null ? null : lineHeight * factor,
        kerning: tracking,
      ).copyWith(
        fontStyle: face == FflFace.georgiaItalic ? FontStyle.italic : null,
        fontFamilyFallback: const ['serif'],
      );
  }
}

/// A `<Text>` at a fixed style (the user's text size is already in the style).
class FflLabel extends StatelessWidget {
  const FflLabel(
    this.text,
    this.style, {
    super.key,
    this.align = TextAlign.left,
    this.lines,
  });
  final String text;
  final TextStyle style;
  final TextAlign align;
  final int? lines;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: style,
    textAlign: align,
    maxLines: lines,
    overflow: lines == null ? null : TextOverflow.ellipsis,
    textScaler: TextScaler.noScaling,
  );
}

/// `<Ionicons name size color />`: one glyph of the bundled Ionicons font.
class FflIcon extends StatelessWidget {
  const FflIcon(this.name, this.size, this.color, {super.key, this.factor = 1});
  final String name;
  final double size, factor;
  final Color color;

  static const _glyphs = {
    'chevron-back': '\u{F229}',
    'chevron-forward': '\u{F23B}',
    'chevron-down': '\u{F232}',
    'add': '\u{F103}',
    'arrow-down': '\u{F12D}',
    'heart': '\u{F36A}',
    'heart-outline': '\u{F377}',
    'shuffle': '\u{F583}',
    'globe-outline': '\u{F350}',
    'share-outline': '\u{F572}',
    'chatbubble-outline': '\u{F215}',
    'checkmark-circle-outline': '\u{F21F}',
  };

  @override
  Widget build(BuildContext context) => Text(
    _glyphs[name] ?? '',
    style: TextStyle(
      fontFamily: 'FolioFeatureLibraryIonicons',
      fontSize: size * factor,
      color: color,
      height: 1,
    ),
    maxLines: 1,
    textScaler: TextScaler.noScaling,
  );
}

// MARK: - surfaces

/// One layer of a CSS `box-shadow` (blur b is a Gaussian of sigma b / 2).
BoxShadow css(
  double y,
  double blur,
  double alpha, {
  double spread = 0,
  int color = 0,
}) {
  final r = (blur / 2 - .5) / .57735;
  return BoxShadow(
    color: rgb(color, alpha),
    offset: Offset(0, y),
    blurRadius: r > 0 ? r : 0,
    spreadRadius: spread,
  );
}

/// `SHADOW`: `0 1px 2px rgba(0,0,0,.04), 0 10px 28px -8px rgba(0,0,0,.12)`.
final fflCardShadow = [css(1, 2, .04), css(10, 28, .12, spread: -8)];

/// A rounded surface with its outer shadows, as a `background`.
BoxDecoration fflSurface(
  double radius, {
  int fill = 0xFFFFFF,
  List<BoxShadow>? shadows,
}) => BoxDecoration(
  color: rgb(fill),
  borderRadius: BorderRadius.circular(radius),
  boxShadow: shadows,
);

/// The round white buttons of the app bars and the chevron circles.
class FflCircle extends StatelessWidget {
  const FflCircle({
    super.key,
    required this.size,
    required this.shadow,
    required this.icon,
    required this.iconSize,
    required this.factor,
    this.iconColor = 0x1F1F1F,
  });
  final double size, iconSize, factor;
  final List<BoxShadow> shadow;
  final String icon;
  final int iconColor;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: fflSurface(size / 2, shadows: shadow),
    child: FflIcon(icon, iconSize, rgb(iconColor), factor: factor),
  );
}

/// `PressScale`: the surface settles to [scale] in 150 ms on a strong ease-out and returns on the
/// same curve; under Reduce Motion it dims to 0.72 instead. [dim] is a row's plain 0.6 dimming.
class FflPress extends StatefulWidget {
  const FflPress({
    super.key,
    required this.child,
    required this.onTap,
    this.scale = .96,
    this.reduced = false,
    this.dim = false,
    this.label,
    this.selected,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool reduced, dim;
  final String? label;
  final bool? selected;

  @override
  State<FflPress> createState() => _FflPressState();
}

class _FflPressState extends State<FflPress>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 150),
  );
  bool _down = false;

  void _set(bool down) {
    if (down == _down) return;
    if (widget.dim || widget.reduced) {
      setState(() => _down = down);
      return;
    }
    _down = down;
    _c.animateTo(
      down ? 1 : 0,
      curve: const Cubic(.23, 1, .32, 1),
      duration: const Duration(milliseconds: 150),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    Widget child = widget.child;
    if (widget.dim || widget.reduced) {
      child = Opacity(
        opacity: _down ? (widget.dim ? .6 : .72) : 1,
        child: child,
      );
    } else {
      child = AnimatedBuilder(
        animation: _c,
        builder: (_, inner) => Transform.scale(
          scale: 1 - (1 - widget.scale) * _c.value,
          child: inner,
        ),
        child: child,
      );
    }
    return Semantics(
      button: true,
      label: widget.label,
      selected: widget.selected,
      enabled: enabled,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _set(true) : null,
        onTapUp: enabled ? (_) => _set(false) : null,
        onTapCancel: enabled ? () => _set(false) : null,
        onTap: widget.onTap,
        child: child,
      ),
    );
  }
}

enum FflLook { primary, dark, secondary }

/// The block's `Button`: primary green, dark, or white with a hairline. [pill] is a fixed 252 pt
/// wide; every other button fills the width it is given.
class FflButton extends StatelessWidget {
  const FflButton({
    super.key,
    required this.title,
    required this.onTap,
    required this.factor,
    this.look = FflLook.primary,
    this.pill = false,
    this.icon,
    this.busy = false,
    this.disabled = false,
    this.reduced = false,
    this.iconScale = 1,
  });
  final String title;
  final VoidCallback onTap;
  final double factor, iconScale;
  final FflLook look;
  final bool pill, busy, disabled, reduced;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final faded = disabled || busy;
    final background = faded
        ? 0x7FBFAE
        : switch (look) {
            FflLook.primary => 0x13775E,
            FflLook.dark => 0x2E2E2E,
            FflLook.secondary => 0xFFFFFF,
          };
    final ink = look == FflLook.secondary ? 0x262626 : 0xFFFFFF;
    final minHeight = look == FflLook.primary ? 52.0 : 48.0;
    final radius = minHeight / 2;
    final shadows = faded
        ? null
        : switch (look) {
            FflLook.primary => [css(10, 22, .9, spread: -12, color: 0x105A46)],
            FflLook.dark => null,
            FflLook.secondary => [css(1, 3, .05)],
          };
    final iconName = icon;
    final isHeart = iconName == 'heart';
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (iconName != null) ...[
          Transform.scale(
            scale: iconScale,
            child: FflIcon(
              iconName,
              iconName == 'add' ? 18 : 17,
              isHeart ? rgb(0xD9534F) : rgb(ink),
              factor: factor,
            ),
          ),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: FflLabel(
            title,
            fflText(
              16,
              faded ? 0xFFFFFF : ink,
              weight: FontWeight.w500,
              factor: factor,
              alpha: faded ? 0xD9 / 255 : 1,
            ),
            align: TextAlign.center,
          ),
        ),
      ],
    );
    final face = Container(
      width: pill ? 252 : double.infinity,
      constraints: BoxConstraints(minHeight: minHeight),
      padding: EdgeInsets.symmetric(horizontal: pill ? 18 : 22),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: rgb(background),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: shadows,
        border: look == FflLook.secondary
            ? Border.all(color: rgb(0xDADADA), width: 1 / 3)
            : null,
      ),
      foregroundDecoration: look == FflLook.primary && !faded
          ? _TopLight(radius)
          : null,
      child: row,
    );
    return FflPress(
      onTap: disabled ? null : onTap,
      reduced: reduced,
      label: title,
      child: face,
    );
  }
}

/// `0px 1px 0px rgba(255,255,255,0.16) inset`: a light line along the button's top edge.
class _TopLight extends Decoration {
  const _TopLight(this.radius);
  final double radius;
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _TopLightPainter(radius);
}

class _TopLightPainter extends BoxPainter {
  _TopLightPainter(this.radius);
  final double radius;
  static final _paint = Paint()..color = rgb(0xFFFFFF, .16);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null) return;
    final shape = RRect.fromRectAndRadius(
      offset & size,
      Radius.circular(radius),
    );
    canvas
      ..save()
      ..clipRRect(shape);
    final band = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(shape)
      ..addRRect(shape.shift(const Offset(0, 1)));
    canvas
      ..drawPath(band, _paint)
      ..restore();
  }
}

/// Three soft dots of a "working" mark.
class FflWorking extends StatelessWidget {
  const FflWorking({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 23,
    height: 9,
    child: Stack(
      children: [
        for (var i = 0; i < 3; i++)
          Positioned(
            left: i * 7.0 - 2,
            top: 0,
            child: Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: rgb(0x4A4A4A, 1 - i * .22),
              ),
            ),
          ),
      ],
    ),
  );
}

/// `statusPill`: three working dots and a line of text.
class FflStatusPill extends StatelessWidget {
  const FflStatusPill(this.text, this.factor, {super.key});
  final String text;
  final double factor;

  @override
  Widget build(BuildContext context) => Container(
    height: 30,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FflWorking(),
        const SizedBox(width: 8),
        Flexible(
          child: FflLabel(
            text,
            fflText(15, 0x1F1F1F, weight: FontWeight.w500, factor: factor),
          ),
        ),
      ],
    ),
  );
}

/// Book covers: Small Rituals is typographic, the tour an illustrated plate with its title set
/// in code. None of the cover text follows the user's text size.
class FflCover extends StatelessWidget {
  const FflCover(this.book, {super.key, required this.large, this.opacity = 1});
  final FflBook book;
  final bool large;
  final double opacity;

  double get _w => large ? 190 : 74;
  double get _h => large ? 268 : 105;

  TextStyle _s(
    double size,
    double largeSize,
    int color, {
    FontWeight weight = FontWeight.w400,
    FflFace face = FflFace.system,
    double? lineHeight,
    double? largeLineHeight,
    double tracking = 0,
  }) => fflText(
    large ? largeSize : size,
    color,
    weight: weight,
    face: face,
    lineHeight: large ? largeLineHeight : lineHeight,
    tracking: tracking,
  );

  @override
  Widget build(BuildContext context) {
    final corner = large ? 8.0 : 4.0;
    Widget cover = ClipRRect(
      borderRadius: BorderRadius.circular(corner),
      child: SizedBox(
        width: _w,
        height: _h,
        child: book == FflBook.noticing ? _tour() : _rituals(),
      ),
    );
    if (large) {
      cover = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(corner),
          boxShadow: [css(14, 26, .45, spread: -10)],
        ),
        child: cover,
      );
    }
    if (opacity < 1) cover = Opacity(opacity: opacity, child: cover);
    return cover;
  }

  Widget _tour() => Stack(
    children: [
      FflImage('cover-everything', _w, _h, fit: BoxFit.cover),
      Positioned(
        left: 6,
        right: 6,
        top: 6,
        child: Column(
          children: [
            FflLabel(
              'THEO MARSH',
              _s(6, 13, 0xF2C94C, weight: FontWeight.w800, tracking: .6),
            ),
            const SizedBox(height: 2),
            FflLabel(
              'A BRIEF TOUR OF\nALMOST\nEVERYTHING',
              _s(
                8.5,
                22,
                0xF5E9C8,
                face: FflFace.georgiaBold,
                lineHeight: 9.5,
                largeLineHeight: 24,
              ),
              align: TextAlign.center,
            ),
          ],
        ),
      ),
    ],
  );

  Widget _rituals() {
    final page = Container(
      color: rgb(0xF4EEDF),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 3),
      // A VStack with spacers: equal gaps, and content that does not fit overflows centred.
      child: OverflowBox(
        minHeight: _h - 18,
        maxHeight: double.infinity,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FflLabel(
              'Small Steps,\nLasting Change',
              _s(
                5,
                11,
                0x2A2A2A,
                weight: FontWeight.w700,
                lineHeight: 6.5,
                largeLineHeight: 14,
              ),
              align: TextAlign.center,
            ),
            FflLabel(
              'Small\nRituals',
              _s(
                17,
                44,
                0xD18A55,
                face: FflFace.georgia,
                lineHeight: 17,
                largeLineHeight: 44,
                tracking: -.5,
              ),
              align: TextAlign.center,
            ),
            FflLabel(
              'A gentle way to build good days',
              _s(3.5, 7, 0x3A3A3A),
              align: TextAlign.center,
            ),
            FflLabel(
              'Mira Wells',
              _s(7, 15, 0x1F1F1F, weight: FontWeight.w700, tracking: .3),
            ),
          ],
        ),
      ),
    );
    return Container(
      color: rgb(0x161616),
      padding: const EdgeInsets.all(3),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: page),
          if (large)
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: rgb(0xF3B53F),
                  border: Border.all(color: rgb(0xF7D27A), width: 2),
                ),
                child: FflLabel(
                  'NEW\nSAMPLE\nREAD',
                  fflText(
                    6.5,
                    0x3A2A10,
                    weight: FontWeight.w800,
                    lineHeight: 7.5,
                  ),
                  align: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
