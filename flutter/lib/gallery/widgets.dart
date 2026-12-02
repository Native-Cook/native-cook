import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'block.dart';
import 'theme.dart';

/// Anything that shows it is pressed: [builder] gets whether a finger is on it.
class GalleryPressable extends StatefulWidget {
  const GalleryPressable({
    super.key,
    required this.onTap,
    required this.builder,
    required this.label,
    this.hint,
    this.selected,
  });

  final VoidCallback onTap;
  final Widget Function(BuildContext context, bool pressed) builder;
  final String label;
  final String? hint;
  final bool? selected;

  @override
  State<GalleryPressable> createState() => _GalleryPressableState();
}

class _GalleryPressableState extends State<GalleryPressable> {
  bool _pressed = false;

  void _press(bool pressed) {
    if (_pressed != pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: widget.label,
    hint: widget.hint,
    selected: widget.selected,
    onTap: widget.onTap,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _press(true),
      onTapUp: (_) => _press(false),
      onTapCancel: () => _press(false),
      onTap: widget.onTap,
      child: widget.builder(context, _pressed),
    ),
  );
}

/// One block as a row of an inset grouped surface: the name, one line of its description and a
/// chevron. [current] marks the block on screen with the gradient.
class GalleryBlockRow extends StatelessWidget {
  const GalleryBlockRow({
    super.key,
    required this.block,
    required this.first,
    required this.last,
    required this.onTap,
    this.detail,
    this.current = false,
    this.compact = false,
  });

  final Block block;
  final bool first;
  final bool last;
  final VoidCallback onTap;

  /// The secondary line; the block's description when null.
  final String? detail;
  final bool current;

  /// The smaller rows of the block menu.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final detail = this.detail ?? block.spec;
    return GalleryPressable(
      label: block.name,
      hint: current ? 'Open now' : null,
      selected: current ? true : null,
      onTap: onTap,
      builder: (context, pressed) => CustomPaint(
        painter: GroupedSegmentPainter(
          fill: pressed ? palette.pressed : palette.surface,
          line: palette.hairline,
          first: first,
          last: last,
          radius: compact ? 12 : 14,
        ),
        child: Stack(
          children: [
            Container(
              constraints: BoxConstraints(minHeight: compact ? 52 : 62),
              padding: EdgeInsets.fromLTRB(
                16,
                compact ? 9 : 11,
                compact ? 12 : 14,
                compact ? 9 : 11,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          block.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: galleryText(
                            compact ? 15 : 16,
                            palette.ink,
                            weight: FontWeight.w600,
                            spacing: -0.2,
                          ),
                        ),
                        if (detail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: galleryText(
                              compact ? 12 : 13,
                              palette.secondary,
                              height: compact ? 16 / 12 : 18 / 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  GalleryChevron(
                    color: palette.secondary.withValues(alpha: 0.7),
                    size: compact ? 11 : 12,
                  ),
                ],
              ),
            ),
            if (current)
              Positioned(
                left: 0,
                top: first ? 10 : 8,
                bottom: last ? 10 : 8,
                width: 3,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.horizontal(
                      right: Radius.circular(2),
                    ),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: galleryGradient,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The last row of a section on the home screen: "See all N".
class GallerySeeAllRow extends StatelessWidget {
  const GallerySeeAllRow({
    super.key,
    required this.count,
    required this.name,
    required this.onTap,
  });

  final int count;
  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    return GalleryPressable(
      label: 'See all $count $name',
      onTap: onTap,
      builder: (context, pressed) => CustomPaint(
        painter: GroupedSegmentPainter(
          fill: pressed ? palette.pressed : palette.surface,
          line: palette.hairline,
          first: false,
          last: true,
        ),
        child: Container(
          height: 48,
          padding: const EdgeInsets.fromLTRB(16, 0, 14, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'See all $count',
                  style: galleryText(15, palette.ink, weight: FontWeight.w500),
                ),
              ),
              GalleryChevron(
                color: palette.secondary.withValues(alpha: 0.7),
                size: 12,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A search field built from EditableText, with a magnifier and a clear button.
class GallerySearchField extends StatelessWidget {
  const GallerySearchField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    required this.onClear,
    this.placeholder = 'Search blocks',
    this.height = 44,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final String placeholder;
  final double height;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final style = galleryText(16, palette.ink);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: focusNode.requestFocus,
      child: Container(
        height: height,
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          color: palette.field,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 17,
              height: 17,
              child: CustomPaint(painter: _MagnifierPainter(palette.secondary)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                label: placeholder,
                textField: true,
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: controller,
                  builder: (context, value, child) => Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      if (value.text.isEmpty)
                        IgnorePointer(
                          child: Text(
                            placeholder,
                            maxLines: 1,
                            style: galleryText(16, palette.secondary),
                          ),
                        ),
                      child!,
                    ],
                  ),
                  child: EditableText(
                    controller: controller,
                    focusNode: focusNode,
                    style: style,
                    cursorColor: palette.ink,
                    backgroundCursorColor: palette.secondary,
                    cursorWidth: 2,
                    cursorRadius: const Radius.circular(1),
                    keyboardAppearance: palette.brightness,
                    textInputAction: TextInputAction.search,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: onChanged,
                    onSubmitted: (_) => focusNode.unfocus(),
                  ),
                ),
              ),
            ),
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => value.text.isEmpty
                  ? const SizedBox(width: 12)
                  : Semantics(
                      label: 'Clear search',
                      button: true,
                      onTap: onClear,
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTap: onClear,
                        child: SizedBox(
                          width: height,
                          height: height,
                          child: Center(
                            child: SizedBox(
                              width: 17,
                              height: 17,
                              child: CustomPaint(
                                painter: _ClearPainter(
                                  palette.secondary,
                                  palette.isDark
                                      ? palette.background
                                      : palette.surface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MagnifierPainter extends CustomPainter {
  _MagnifierPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.12
      ..strokeCap = StrokeCap.round;
    final r = s * 0.32;
    final c = Offset(s * 0.42, s * 0.42);
    canvas.drawCircle(c, r, paint);
    final d = r / math.sqrt2;
    canvas.drawLine(
      c + Offset(d, d),
      Offset(s * 0.9, s * 0.9),
      paint..strokeWidth = s * 0.14,
    );
  }

  @override
  bool shouldRepaint(_MagnifierPainter old) => old.color != color;
}

class _ClearPainter extends CustomPainter {
  _ClearPainter(this.color, this.cross);

  final Color color;
  final Color cross;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final c = size.center(Offset.zero);
    canvas.drawCircle(c, s / 2, Paint()..color = color.withValues(alpha: 0.6));
    final paint = Paint()
      ..color = cross
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    final d = s * 0.18;
    canvas
      ..drawLine(c + Offset(-d, -d), c + Offset(d, d), paint)
      ..drawLine(c + Offset(d, -d), c + Offset(-d, d), paint);
  }

  @override
  bool shouldRepaint(_ClearPainter old) =>
      old.color != color || old.cross != cross;
}

/// On iOS a strip on the left edge that goes back when swiped to the right, since the gallery's
/// routes have no swipe-back of their own.
class GalleryEdgeBack extends StatelessWidget {
  const GalleryEdgeBack({super.key, required this.onBack, this.label});

  final VoidCallback onBack;
  final String? label;

  @override
  Widget build(BuildContext context) {
    double distance = 0;
    final padding = MediaQuery.paddingOf(context);
    return Positioned(
      left: 0,
      top: padding.top,
      bottom: padding.bottom,
      width: 18,
      child: Semantics(
        label: label ?? 'Back',
        button: true,
        onTap: onBack,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) => distance = 0,
          onHorizontalDragUpdate: (details) => distance += details.delta.dx,
          onHorizontalDragEnd: (details) {
            if (distance > 48 || (details.primaryVelocity ?? 0) > 500) {
              onBack();
            }
          },
        ),
      ),
    );
  }
}
