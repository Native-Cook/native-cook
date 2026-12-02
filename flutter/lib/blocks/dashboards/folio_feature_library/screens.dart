import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'frame.dart';
import 'motion.dart';
import 'parts.dart';

// The screens (FolioFeatureLibraryExplore/Library/Detail/Sheets.swift) as widget trees of the
// engine's state. What moves every frame sits in `FflLive` builders over the frame's numbers; the
// rest is rebuilt only when the engine's shown state changes.

/// What the screens read from the block's State.
abstract class FflHost {
  FflEngine get engine;
  FflFrame get frame;
  Listenable get tick;
  double get clockNow;
  double get typeScale;
  ScrollController controller(FflScroller id);
  GlobalKey get recentKey;
  List<GlobalKey> get featureKeys;

  /// Runs a handler on the engine at the current time, then wakes the clock.
  void act(void Function(FflEngine e, double now) handler);

  /// A scroll view's notifications (drags take it over).
  Widget scrollable(FflScroller id, Widget child);
}

/// A part that is rebuilt every frame from the frame's numbers.
class FflLive extends StatelessWidget {
  const FflLive({
    super.key,
    required this.host,
    required this.builder,
    this.child,
  });
  final FflHost host;
  final Widget Function(FflFrame f, Widget? child) builder;
  final Widget? child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: host.tick,
    builder: (_, child) => builder(host.frame, child),
    child: child,
  );
}

/// The block's scroll physics: iOS bounce; [interval] snaps like React Native's `snapToInterval`.
class FflScrollPhysics extends BouncingScrollPhysics {
  const FflScrollPhysics({super.parent, this.interval, this.snaps});
  final double? interval;

  /// Whether a finger released the view (a scripted `jumpTo` must not snap).
  final bool Function()? snaps;

  @override
  FflScrollPhysics applyTo(ScrollPhysics? ancestor) => FflScrollPhysics(
    parent: buildParent(ancestor),
    interval: interval,
    snaps: snaps,
  );

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final step = interval;
    if (step == null ||
        step <= 0 ||
        !(snaps?.call() ?? false) ||
        position.outOfRange ||
        position.maxScrollExtent <= 0) {
      return super.createBallisticSimulation(position, velocity);
    }
    final fractional = position.pixels / step;
    final index = velocity > 50
        ? fractional.ceilToDouble()
        : velocity < -50
        ? fractional.floorToDouble()
        : fractional.roundToDouble();
    final target = (index * step).clamp(0.0, position.maxScrollExtent);
    if ((target - position.pixels).abs() < .5 && velocity.abs() < 50) {
      return null;
    }
    return ScrollSpringSimulation(
      SpringDescription.withDampingRatio(mass: 1, stiffness: 180, ratio: 1),
      position.pixels,
      target,
      velocity,
      tolerance: toleranceFor(position),
    );
  }
}

/// Blurred edges at the top and bottom of a scroll view (`ProgressiveBlurViewport`, 28 pt):
/// stacked bands whose blurs compound towards the outer edge.
class FflBlurEdges extends StatelessWidget {
  const FflBlurEdges({super.key, required this.child, required this.enabled});
  final Widget child;
  final bool enabled;

  static const _sigmas = [1.2, 2.4, 4.0, 6.0];

  Widget _edge(bool top) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 4; i++)
        ClipRect(
          child: BackdropFilter(
            filter: ui.ImageFilter.blur(
              sigmaX: _sigmas[top ? 3 - i : i],
              sigmaY: _sigmas[top ? 3 - i : i],
            ),
            child: const SizedBox(height: 7, width: double.infinity),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return Stack(
      children: [
        Positioned.fill(child: child),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(child: _edge(true)),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(child: _edge(false)),
        ),
      ],
    );
  }
}

// MARK: - Explore

/// One card of the Featured carousel: the artwork, the title and three lines of copy on a white
/// card. The same view is the card that grows into the loading screen.
class FflFeatureCard extends StatelessWidget {
  const FflFeatureCard({
    super.key,
    required this.item,
    required this.width,
    required this.height,
    required this.typeScale,
    this.clips = false,
  });
  final FflFeature item;
  final double width, height, typeScale;
  final bool clips;

  @override
  Widget build(BuildContext context) {
    final f15 = typeScale > 1.5 ? 1.5 : typeScale;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 0),
      child: Column(
        children: [
          FflImage(item.art, 172, 172),
          const SizedBox(height: 6),
          FflLabel(
            item.title,
            fflText(
              20,
              item.ink,
              weight: FontWeight.w600,
              lineHeight: 23,
              tracking: -.4,
              factor: f15,
            ),
            align: TextAlign.center,
          ),
          const SizedBox(height: 10),
          FflLabel(
            item.body,
            fflText(14, 0x555555, lineHeight: 17, factor: typeScale),
            align: TextAlign.center,
            lines: 3,
          ),
        ],
      ),
    );
    return Container(
      width: width,
      height: height,
      clipBehavior: clips ? Clip.antiAlias : Clip.none,
      decoration: fflSurface(28, shadows: fflCardShadow),
      child: OverflowBox(
        alignment: Alignment.topCenter,
        maxHeight: double.infinity,
        child: content,
      ),
    );
  }
}

/// `AppRow`: an icon and three lines.
class FflAppRow extends StatelessWidget {
  const FflAppRow({
    super.key,
    required this.app,
    required this.typeScale,
    required this.onTap,
  });
  final FflApp app;
  final double typeScale;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FflPress(
    dim: true,
    onTap: onTap,
    label: app.name,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 79),
      child: Row(
        children: [
          ClipOval(
            child: FflImage('icon-${app.icon + 1}', 64, 64, fit: BoxFit.cover),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FflLabel(
                  app.name,
                  fflText(
                    16,
                    0x111111,
                    weight: FontWeight.w500,
                    factor: typeScale,
                  ),
                  lines: 1,
                ),
                const SizedBox(height: 1),
                FflLabel(app.handle, fflText(13, 0x555555, factor: typeScale)),
                const SizedBox(height: 3),
                FflLabel(
                  app.body,
                  fflText(14, 0x555555, lineHeight: 17, factor: typeScale),
                  lines: 2,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class FflExplore extends StatelessWidget {
  const FflExplore(this.host, {super.key});
  final FflHost host;

  FflEngine get e => host.engine;
  double get s => host.typeScale;

  TextStyle get _sectionStyle => fflText(
    22,
    0x111111,
    weight: FontWeight.w600,
    tracking: -.4,
    factor: s > 1.7 ? 1.7 : s,
  );

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(19, 22, 19, 14),
    child: FflLabel(text, _sectionStyle),
  );

  Widget _sectionRow(String text, double top) => Padding(
    padding: EdgeInsets.fromLTRB(0, top, 19, 14),
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 19),
            child: FflLabel(text, _sectionStyle, lines: 1),
          ),
        ),
        FflCircle(
          size: 34,
          shadow: [css(2, 8, .08)],
          icon: 'chevron-forward',
          iconSize: 16,
          iconColor: 0x3A3A3A,
          factor: s,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final f = host.frame;
    final reduced = f.reduced;
    final cards = SizedBox(
      height: 344,
      child: host.scrollable(
        FflScroller.carousel,
        SingleChildScrollView(
          controller: host.controller(FflScroller.carousel),
          scrollDirection: Axis.horizontal,
          physics: FflScrollPhysics(
            parent: const AlwaysScrollableScrollPhysics(),
            interval: e.cardWidth + 14,
            snaps: () => host.engine.dragging.contains(FflScroller.carousel),
          ),
          padding: const EdgeInsets.fromLTRB(19, 0, 19, 14),
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < FflData.features.length; i++) ...[
                if (i > 0) const SizedBox(width: 14),
                FflPress(
                  key: host.featureKeys[i],
                  scale: .98,
                  reduced: reduced,
                  label: 'Open ${FflData.features[i].name}',
                  onTap: () => host.act((e, now) => e.openFeature(now, i)),
                  child: FflFeatureCard(
                    item: FflData.features[i],
                    width: e.cardWidth,
                    height: 330,
                    typeScale: s,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

    final invite = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 19),
      child: FflPress(
        scale: .98,
        reduced: reduced,
        label: 'You’ve got 1 Invite!',
        onTap: () =>
            host.act((e, now) => e.openNotice(now, FflData.inviteNotice)),
        child: Container(
          padding: const EdgeInsets.fromLTRB(22, 26, 14, 26),
          decoration: fflSurface(26, shadows: fflCardShadow),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FflLabel(
                      'You’ve got 1 Invite!',
                      fflText(
                        20,
                        0x111111,
                        weight: FontWeight.w600,
                        tracking: -.4,
                        factor: s > 1.6 ? 1.6 : s,
                      ),
                    ),
                    const SizedBox(height: 10),
                    FflLabel(
                      'Great apps start with great people. Invite friends with taste who can help improve Folio.',
                      fflText(13, 0x3A3A3A, lineHeight: 16, factor: s),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _avatars(),
            ],
          ),
        ),
      ),
    );

    final offset = FflData.categories.indexOf(e.activeCategory);
    final popular = [
      for (var i = 0; i < FflData.apps.length; i++)
        if (e.activeCategory == 'Health & Fitness' || (i + offset) % 2 == 0)
          FflData.apps[i],
    ];

    return Padding(
      padding: EdgeInsets.only(
        top: f.insetTop - 14,
        bottom: f.insetBottom + 110,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('Featured'),
          cards,
          _sectionTitle('Invites'),
          invite,
          _sectionRow('Popular', 26),
          SizedBox(
            height: 50,
            child: host.scrollable(
              FflScroller.categories,
              SingleChildScrollView(
                controller: host.controller(FflScroller.categories),
                scrollDirection: Axis.horizontal,
                physics: const FflScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(19, 0, 19, 14),
                clipBehavior: Clip.none,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final c in FflData.categories) ...[
                      if (c != FflData.categories.first)
                        const SizedBox(width: 8),
                      _categoryChip(c),
                    ],
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 19),
            child: Column(
              children: [
                for (final app in popular)
                  FflAppRow(
                    app: app,
                    typeScale: s,
                    onTap: () => host.act(
                      (e, now) => e.openNotice(now, '${app.name}: ${app.body}'),
                    ),
                  ),
              ],
            ),
          ),
          _sectionRow('Recently added', 14),
          Padding(
            key: host.recentKey,
            padding: const EdgeInsets.symmetric(horizontal: 19),
            child: Column(
              children: [
                for (final app in FflData.recent)
                  FflAppRow(
                    app: app,
                    typeScale: s,
                    onTap: () => host.act(
                      (e, now) => e.openFeature(now, 0, FflOrigin.recent),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatar(int index, double size, double x, double y) => Positioned(
    left: x,
    top: y,
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(shape: BoxShape.circle, color: rgb(0xE4E4E4)),
      foregroundDecoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: rgb(0xFFFFFF), width: 2),
      ),
      child: ClipOval(
        child: FflImage('avatar-${index + 1}', size, size, fit: BoxFit.cover),
      ),
    ),
  );

  Widget _avatars() => SizedBox(
    width: 92,
    height: 76,
    child: Stack(
      children: [
        _avatar(0, 40, 0, 6),
        _avatar(1, 46, 34, 0),
        _avatar(2, 44, 16, 32),
        Positioned(
          left: 50,
          top: 54,
          child: Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rgb(0x8A8794),
              border: Border.all(color: rgb(0xFFFFFF), width: 2),
            ),
            child: FflIcon('add', 12, rgb(0xFFFFFF), factor: s),
          ),
        ),
      ],
    ),
  );

  Widget _categoryChip(String category) {
    final active = e.activeCategory == category;
    return FflPress(
      dim: false,
      scale: 1,
      label: category,
      selected: active,
      onTap: () => host.act((e, now) => e.selectCategory(now, category)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: fflSurface(
          18,
          fill: active ? 0x050505 : 0xFAFAFA,
          shadows: [css(1, 3, .06)],
        ),
        child: FflLabel(
          category,
          fflText(
            14,
            active ? 0xFFFFFF : 0x111111,
            weight: FontWeight.w500,
            factor: s,
          ),
        ),
      ),
    );
  }
}

/// The frosted Home and Explore pill with the plus button.
class FflFloatingNav extends StatelessWidget {
  const FflFloatingNav(this.host, {super.key});
  final FflHost host;

  @override
  Widget build(BuildContext context) {
    final e = host.engine;
    final f = host.frame;
    final s = host.typeScale;
    final home = FflPress(
      dim: false,
      scale: 1,
      label: 'Home',
      onTap: () => host.act((e, now) => e.scrollHome(now)),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Container(
          constraints: const BoxConstraints(minWidth: 92),
          height: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [rgb(0x9FD8FF), rgb(0xD9F0FF, 0)],
              stops: const [0, 40 / 92],
            ),
          ),
          child: FflLabel('Home', fflText(15, 0x333333, factor: s)),
        ),
      ),
    );
    final explore = Container(
      constraints: const BoxConstraints(minWidth: 92),
      height: 52,
      alignment: Alignment.center,
      decoration: fflSurface(26, shadows: [css(2, 8, .10)]),
      child: FflLabel(
        'Explore',
        fflText(15, 0x111111, weight: FontWeight.w500, factor: s),
      ),
    );
    final pill = CustomPaint(
      painter: const _PillShadow(),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: rgb(0xFFFFFF, 0xB8 / 255),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: rgb(0xFFFFFF, 0xE6 / 255), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [home, explore],
            ),
          ),
        ),
      ),
    );
    final plus = FflPress(
      dim: false,
      scale: 1,
      label: 'Create a collection',
      onTap: () => host.act((e, now) => e.openFeature(now, 0, FflOrigin.plus)),
      child: Container(
        width: 56,
        height: 56,
        alignment: Alignment.center,
        decoration: fflSurface(
          28,
          fill: 0x333333,
          shadows: [css(10, 22, .5, spread: -8)],
        ),
        child: FflIcon('add', 26, rgb(0xFFFFFF), factor: s),
      ),
    );
    final visible = e.screen == FflScreen.explore;
    return Positioned(
      left: 20,
      right: 20,
      bottom: f.insetBottom - 14,
      child: IgnorePointer(
        ignoring: !e.exploreVisible,
        child: Opacity(
          opacity: visible ? 1 : 0,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [pill, const Spacer(), plus],
          ),
        ),
      ),
    );
  }
}

/// The pill's drop shadow, drawn only outside its translucent face.
class _PillShadow extends CustomPainter {
  const _PillShadow();

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(30),
    );
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(80))
      ..addRRect(shape);
    canvas
      ..save()
      ..clipPath(outside)
      ..drawRRect(
        shape.deflate(8).shift(const Offset(0, 10)),
        Paint()
          ..color = rgb(0, .22)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 15),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_PillShadow oldDelegate) => false;
}

// MARK: - Library

class FflLibrary extends StatelessWidget {
  const FflLibrary(this.host, {super.key});
  final FflHost host;

  FflEngine get e => host.engine;
  double get s => host.typeScale;

  Widget _bookCard(Widget cover, FflBookData book, int? nameLines) => Container(
    padding: const EdgeInsets.all(12),
    decoration: fflSurface(20, shadows: fflCardShadow),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FflLabel(
                  book.title,
                  fflText(
                    16,
                    0x111111,
                    weight: FontWeight.w500,
                    lineHeight: 20,
                    factor: s,
                  ),
                  lines: nameLines,
                ),
                const SizedBox(height: 3),
                FflLabel(book.author, fflText(13, 0x555555, factor: s)),
                const SizedBox(height: 10),
                FflLabel(
                  book.blurb,
                  fflText(13, 0x555555, lineHeight: 16, factor: s),
                  lines: 3,
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _content() {
    final f = host.frame;
    final filter = Padding(
      padding: const EdgeInsets.fromLTRB(2, 0, 2, 18),
      child: Row(
        children: [
          Flexible(
            child: FflLabel(
              'FILTER LIBRARY',
              fflText(
                12,
                0x7A7A7A,
                weight: FontWeight.w500,
                tracking: .8,
                factor: s,
              ),
            ),
          ),
          const Spacer(),
          Container(
            height: 32,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: fflSurface(16, shadows: [css(1, 4, .06)]),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FflLabel(
                  'All Books',
                  fflText(14, 0x1F1F1F, weight: FontWeight.w500, factor: s),
                ),
                const SizedBox(width: 6),
                FflIcon('chevron-down', 15, rgb(0x2A2A2A), factor: s),
              ],
            ),
          ),
        ],
      ),
    );

    final generated = e.generated
        ? FflLive(
            host: host,
            builder: (f, child) {
              final enter = e.entering('book', .42, curve: FflCurve.out);
              return Opacity(
                opacity: clamp01(enter),
                child: Transform.translate(
                  offset: Offset(0, -14 * (1 - enter)),
                  child: child,
                ),
              );
            },
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FflPress(
                scale: .98,
                reduced: f.reduced,
                label: 'Read Small Rituals',
                onTap: () =>
                    host.act((e, now) => e.openDetail(now, FflBook.rituals)),
                child: _bookCard(
                  e.coverReady
                      ? FflLive(
                          host: host,
                          builder: (f, _) {
                            final shown = e.entering('cover', .36);
                            final cover = FflCover(
                              FflBook.rituals,
                              large: false,
                              opacity: shown,
                            );
                            if (shown >= 1) return cover;
                            // The cover fades in over the grey placeholder.
                            return Stack(children: [_placeholder(), cover]);
                          },
                        )
                      : _placeholder(),
                  FflData.rituals,
                  null,
                ),
              ),
            ),
          )
        : null;

    final noticing = FflLive(
      host: host,
      builder: (f, child) {
        final progress = e.entering('bookShift', .32, curve: FflCurve.out);
        final slide = e.since['bookShift'] != null
            ? -e.bookCardHeight * (1 - progress)
            : 0.0;
        return Transform.translate(offset: Offset(0, slide), child: child);
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FflPress(
          scale: .98,
          reduced: f.reduced,
          label: 'Read A Brief Tour of Almost Everything',
          onTap: () =>
              host.act((e, now) => e.openDetail(now, FflBook.noticing)),
          child: _bookCard(
            const FflCover(FflBook.noticing, large: false),
            FflData.noticing,
            2,
          ),
        ),
      ),
    );

    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: f.height + e.introHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          e.introHeight + 18,
          18,
          130 + f.insetBottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [filter, ?generated, noticing],
        ),
      ),
    );
  }

  /// The grey cover placeholder a white highlight sweeps until the cover arrives.
  Widget _placeholder() => ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: Container(
      width: 74,
      height: 105,
      color: rgb(0xD6D6D6),
      child: FflLive(
        host: host,
        builder: (f, _) => Stack(
          children: [
            Positioned(
              left: f.shimmerX,
              top: 0,
              bottom: 0,
              width: 60,
              child: Opacity(
                opacity: f.shimmerOpacity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        rgb(0xFFFFFF, 0),
                        rgb(0xFFFFFF, 0xCC / 255),
                        rgb(0xFFFFFF, 0),
                      ],
                      stops: const [0, .5, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _chip(List<Widget> children) => Container(
    height: 30,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: rgb(0xF5F5F5),
      borderRadius: BorderRadius.circular(15),
    ),
    child: Row(mainAxisSize: MainAxisSize.min, children: children),
  );

  /// Remix and Get share the row like Yoga's `flexGrow: 1`: each its own width plus half the rest.
  Widget _buttons(double width) {
    final remixLabel = 'Remix', getLabel = e.saved ? 'Added' : 'Get';
    double natural(String label) {
      final text = textPainter(
        label,
        fflText(16, 0xFFFFFF, weight: FontWeight.w500, factor: s),
      ).width;
      return 44 + 8 + text + 17 * s;
    }

    final a = natural(remixLabel), b = natural(getLabel);
    final extra = (width - 6 - a - b) / 2;
    return Row(
      children: [
        SizedBox(
          width: a + extra,
          child: FflButton(
            title: remixLabel,
            look: FflLook.dark,
            icon: 'shuffle',
            factor: s,
            reduced: host.frame.reduced,
            onTap: () => host.act((e, now) => e.openTopics(now)),
          ),
        ),
        const SizedBox(width: 6),
        SizedBox(
          width: b + extra,
          child: FflButton(
            title: getLabel,
            look: FflLook.dark,
            icon: 'arrow-down',
            factor: s,
            reduced: host.frame.reduced,
            onTap: () => host.act((e, now) => e.toggleSaved(now)),
          ),
        ),
      ],
    );
  }

  Widget _headerContent() {
    final f = host.frame;
    final feature = FflData.features[e.feature];
    final width = f.width - 20;
    return SizedBox(
      width: width,
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, f.insetTop + 76, 18, 8),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _chip([
                  ClipOval(
                    child: FflImage('avatar-1', 18, 18, fit: BoxFit.cover),
                  ),
                  const SizedBox(width: 6),
                  FflLabel(
                    'mirawells',
                    fflText(13, 0x1F1F1F, weight: FontWeight.w500, factor: s),
                  ),
                ]),
                const SizedBox(width: 10),
                _chip([
                  FflIcon('globe-outline', 15, rgb(0x2A2A2A), factor: s),
                  const SizedBox(width: 6),
                  FflLabel(
                    'Public',
                    fflText(13, 0x1F1F1F, weight: FontWeight.w500, factor: s),
                  ),
                ]),
              ],
            ),
            const SizedBox(height: 18),
            FflLabel(
              feature.name,
              fflText(
                20,
                0x111111,
                weight: FontWeight.w600,
                tracking: -.3,
                factor: s,
              ),
              align: TextAlign.center,
            ),
            const SizedBox(height: 8),
            FflLabel(
              feature.body,
              fflText(13.5, 0x3A3A3A, lineHeight: 17, factor: s),
              align: TextAlign.center,
            ),
            const SizedBox(height: 60),
            _buttons(width - 36),
            const SizedBox(height: 8),
            Container(
              width: 56,
              height: 4,
              decoration: BoxDecoration(
                color: rgb(0xE4E4E4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _appBar(FflFrame f) {
    final status = e.statusText;
    return Positioned(
      left: 18,
      right: 18,
      top: f.insetTop + 8,
      child: Row(
        children: [
          FflPress(
            dim: false,
            scale: 1,
            label: 'Back to Explore',
            onTap: () => host.act((e, now) => e.closeLibrary(now)),
            child: FflCircle(
              size: 46,
              shadow: [css(2, 10, .08)],
              icon: 'chevron-back',
              iconSize: 22,
              factor: s,
            ),
          ),
          Expanded(
            child: Center(
              child: status == null
                  ? const SizedBox()
                  : FflLive(
                      host: host,
                      builder: (f, child) => Opacity(
                        opacity: clamp01(e.entering('status', .2)),
                        child: child,
                      ),
                      child: FflStatusPill(status, s),
                    ),
            ),
          ),
          FflPress(
            dim: false,
            scale: 1,
            label: 'Share collection',
            onTap: () =>
                host.act((e, now) => e.openNotice(now, FflData.shareNotice)),
            child: FflCircle(
              size: 46,
              shadow: [css(2, 10, .08)],
              icon: 'share-outline',
              iconSize: 20,
              factor: s,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = host.frame;
    final visible = e.libraryVisible;
    final list = host.scrollable(
      FflScroller.library,
      SingleChildScrollView(
        controller: host.controller(FflScroller.library),
        physics: const FflScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        child: _content(),
      ),
    );
    final header = _headerContent();
    final orb = FflImage('glass-book-blue', 60, 60);
    return FflLive(
      host: host,
      builder: (f, child) =>
          Transform.translate(offset: Offset(f.libraryTX, 0), child: child),
      child: IgnorePointer(
        ignoring: !visible,
        child: Stack(
          children: [
            Positioned.fill(
              child: FflLive(
                host: host,
                builder: (f, child) => Transform.translate(
                  offset: Offset(0, f.listShift),
                  child: child,
                ),
                child: FflBlurEdges(enabled: visible, child: list),
              ),
            ),
            FflLive(
              host: host,
              builder: (f, _) => Positioned(
                left: f.headerLeft,
                top: f.headerTop,
                width: f.headerWidth,
                height: f.headerHeight,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: fflSurface(
                    f.headerRadius,
                    shadows: fflCardShadow,
                  ),
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned(left: f.orbLeft, top: f.orbTop, child: orb),
                      Positioned(
                        left: 0,
                        top: 0,
                        child: IgnorePointer(
                          ignoring: f.collapse >= .5 || !visible,
                          child: Opacity(
                            opacity: clamp01(f.headerContentOpacity),
                            child: Transform.translate(
                              offset: Offset(0, f.headerContentTY),
                              child: header,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _appBar(f),
            Positioned(
              left: 0,
              right: 0,
              bottom: f.insetBottom + 14,
              child: Center(
                child: FflButton(
                  title: 'Generate New',
                  pill: true,
                  icon: 'add',
                  factor: s,
                  reduced: f.reduced,
                  onTap: () => host.act((e, now) => e.openTopics(now)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// `OpeningCollection`: the loading lens between a card and its library. An empty neutral lens
/// turns green and the open book resolves inside it.
class FflLoader extends StatelessWidget {
  const FflLoader(this.host, {super.key});
  final FflHost host;

  @override
  Widget build(BuildContext context) {
    final f = host.frame;
    final s = host.typeScale;
    final top = s > 1.4 ? f.insetTop + 64 : f.height * .36;
    final feature = FflData.features[host.engine.feature];
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [rgb(0xFAFAFA), rgb(0xE9E9E9)],
              ),
            ),
          ),
        ),
        Positioned(
          left: 16,
          top: f.insetTop + 8,
          child: FflPress(
            dim: false,
            scale: 1,
            label: 'Cancel opening and return to Explore',
            onTap: () => host.act((e, now) => e.closeLibrary(now)),
            child: Container(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              alignment: Alignment.center,
              child: FflIcon('chevron-back', 21, rgb(0x363C34), factor: s),
            ),
          ),
        ),
        Positioned(
          left: 20,
          right: 20,
          top: top,
          child: FflLive(
            host: host,
            builder: (f, _) => Column(
              children: [
                SizedBox(
                  width: 148,
                  height: 148,
                  child: Stack(
                    children: [
                      FflImage(
                        'glass-lens-neutral',
                        148,
                        148,
                        opacity: .65 * f.shellOpacity,
                      ),
                      FflImage(
                        'glass-lens-green',
                        148,
                        148,
                        opacity: f.greenOpacity,
                      ),
                      FflImage(
                        'glass-book-blue',
                        148,
                        148,
                        opacity: f.iconOpacity,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Opacity(
                  opacity: f.loaderTitleOpacity,
                  child: FflLabel(
                    feature.name,
                    fflText(
                      19,
                      0x111111,
                      weight: FontWeight.w600,
                      tracking: -.3,
                      factor: s,
                    ),
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(height: 6),
                FflLabel(
                  'Loading…',
                  fflText(13, 0x8A8A8A, factor: s),
                  align: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// MARK: - Detail

class FflDetail extends StatelessWidget {
  const FflDetail(this.host, {super.key});
  final FflHost host;

  FflEngine get e => host.engine;
  double get s => host.typeScale;

  TextStyle get _paragraph => fflText(15, 0x2A2A2A, lineHeight: 22, factor: s);

  Widget _section(String title, Widget? content) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Container(
      constraints: const BoxConstraints(minHeight: 96),
      padding: const EdgeInsets.all(18),
      decoration: fflSurface(22, shadows: [css(1, 3, .04)]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: FflLabel(
              title,
              fflText(17, 0x111111, weight: FontWeight.w600, factor: s),
            ),
          ),
          ?content,
        ],
      ),
    ),
  );

  Widget _fade(double delay, Widget child) => FflLive(
    host: host,
    builder: (f, child) => Opacity(
      opacity: clamp01(e.entering('detailText', .32, delay: delay)),
      child: child,
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) {
    final f = host.frame;
    final book = FflData.book(e.selectedBook);
    final filled = e.detailReady || f.reduced;
    final bookmarked = e.bookmarked;
    final author = book.author;
    final initials = author.split(' ').map((w) => w[0]).join();

    final content = Padding(
      padding: EdgeInsets.fromLTRB(18, f.insetTop + 64, 18, f.insetBottom + 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 6),
          Center(child: FflCover(e.selectedBook, large: true)),
          const SizedBox(height: 22),
          FflLabel(
            book.title,
            fflText(
              27,
              0x111111,
              face: FflFace.georgia,
              lineHeight: 33,
              factor: s,
            ),
            align: TextAlign.center,
          ),
          const SizedBox(height: 4),
          FflLabel(
            author,
            fflText(17, 0x555555, face: FflFace.georgiaItalic, factor: s),
            align: TextAlign.center,
          ),
          const SizedBox(height: 22),
          FflLive(
            host: host,
            builder: (f, _) => FflButton(
              title: bookmarked ? 'Saved to Favorites' : 'Save to Favorites',
              look: FflLook.secondary,
              icon: bookmarked ? 'heart' : 'heart-outline',
              iconScale: bookmarked
                  ? e.zoom('heart', const FflSpring(11, 300))
                  : 1,
              factor: s,
              reduced: f.reduced,
              onTap: () => host.act((e, now) => e.toggleBookmark(now)),
            ),
          ),
          const SizedBox(height: 14),
          FflButton(
            title: 'Read',
            factor: s,
            reduced: f.reduced,
            onTap: () => host.act((e, now) => e.read(now)),
          ),
          const SizedBox(height: 30),
          _section(
            'What’s it about?',
            filled
                ? _fade(
                    0,
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: FflLabel(book.summary, _paragraph),
                    ),
                  )
                : null,
          ),
          _section(
            'What you’ll learn',
            filled
                ? _fade(
                    1,
                    Column(
                      children: [
                        for (final line in book.lessons)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 8),
                                  child: Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: rgb(0x1E6FEF),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(child: FflLabel(line, _paragraph)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  )
                : null,
          ),
          _section(
            'Meet the author',
            filled
                ? _fade(
                    2.4,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: ClipOval(
                            child: Container(
                              width: 60,
                              height: 60,
                              color: rgb(0xD4D4D4),
                              child: e.authorReady
                                  ? FflLive(
                                      host: host,
                                      builder: (f, _) => FflImage(
                                        'author',
                                        60,
                                        60,
                                        fit: BoxFit.cover,
                                        opacity: e.entering('author', .4),
                                      ),
                                    )
                                  : null,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 12),
                              Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: author,
                                      style: _paragraph.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: rgb(0x1F1F1F),
                                      ),
                                    ),
                                    const TextSpan(
                                      text:
                                          ' is a writer and designer who studies attention, routines and the small things that shape a day.',
                                    ),
                                  ],
                                ),
                                style: _paragraph,
                                textScaler: TextScaler.noScaling,
                              ),
                              for (final p in const [
                                'Her essays on everyday habits are read in classrooms, studios and kitchens, and are known for turning research into steps anyone can try tonight.',
                                'Her work draws on behavioral science and years of designing calm, useful products, but is written in a warm, plain style.',
                                'This original sample is included locally, so your reading stays available offline.',
                              ]) ...[
                                const SizedBox(height: 12),
                                FflLabel(p, _paragraph),
                              ],
                              if (e.authorReady) _sourcePill(initials),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                : null,
          ),
        ],
      ),
    );

    final visible = e.detailVisible;
    return FflLive(
      host: host,
      builder: (f, child) => Opacity(
        opacity: clamp01(f.detailOpacity),
        child: Transform.translate(offset: Offset(f.detailTX, 0), child: child),
      ),
      child: IgnorePointer(
        ignoring: !visible,
        child: ColoredBox(
          color: rgb(0xF6F6F6),
          child: Stack(
            children: [
              Positioned.fill(
                child: FflBlurEdges(
                  enabled: visible,
                  child: host.scrollable(
                    FflScroller.detail,
                    SingleChildScrollView(
                      controller: host.controller(FflScroller.detail),
                      physics: const FflScrollPhysics(
                        parent: AlwaysScrollableScrollPhysics(),
                      ),
                      child: content,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 18,
                right: 18,
                top: f.insetTop + 8,
                child: Row(
                  children: [
                    FflPress(
                      dim: false,
                      scale: 1,
                      label: 'Back to library',
                      onTap: () => host.act((e, now) => e.backToLibrary(now)),
                      child: FflCircle(
                        size: 46,
                        shadow: [css(2, 10, .08)],
                        icon: 'chevron-back',
                        iconSize: 22,
                        factor: s,
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: e.statusText == null
                            ? const SizedBox()
                            : FflStatusPill(e.statusText!, s),
                      ),
                    ),
                    FflPress(
                      dim: false,
                      scale: 1,
                      label: bookmarked
                          ? 'Remove from favorites'
                          : 'Save to favorites',
                      onTap: () => host.act((e, now) => e.toggleBookmark(now)),
                      child: FflCircle(
                        size: 46,
                        shadow: [css(2, 10, .08)],
                        icon: 'chatbubble-outline',
                        iconSize: 19,
                        factor: s,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sourcePill(String initials) => Padding(
    padding: const EdgeInsets.only(top: 14),
    child: Container(
      height: 34,
      padding: const EdgeInsets.only(left: 8, right: 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: rgb(0xE2E2E2), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rgb(0x111111),
            ),
            child: FflLabel(
              initials,
              fflText(8, 0xFFFFFF, weight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 8),
          FflLabel(
            '1 SOURCE',
            fflText(12, 0x6A6A6A, face: FflFace.menlo, tracking: .8, factor: s),
          ),
        ],
      ),
    ),
  );
}

// MARK: - Sheets

/// The topic sheet: a dimmed backdrop and a sheet that rises from the bottom.
class FflTopicsSheet extends StatefulWidget {
  const FflTopicsSheet(this.host, {super.key});
  final FflHost host;

  @override
  State<FflTopicsSheet> createState() => _FflTopicsSheetState();
}

class _FflTopicsSheetState extends State<FflTopicsSheet> {
  final _chip = FflChip(0, 0, 0);
  final _field = TextEditingController();
  final _focus = FocusNode();

  FflHost get host => widget.host;
  FflEngine get e => host.engine;
  double get s => host.typeScale;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        host.act((e, now) => e.topicFieldFocused(now));
      } else {
        host.act((e, now) => e.topicFieldBlurred(now));
      }
    });
  }

  @override
  void dispose() {
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  Widget _topic(String topic) {
    final selected = e.selected.contains(topic);
    final more = FflData.moreTopics.indexOf(topic);
    final face = Container(
      height: 40,
      alignment: Alignment.center,
      decoration: selected
          ? fflSurface(
              20,
              fill: 0x1E6FEF,
              shadows: [css(4, 12, .7, spread: -4, color: 0x1E6FEF)],
            )
          : fflSurface(20, fill: 0xF2F2F4, shadows: [css(2, 6, .08)]),
      foregroundDecoration: selected
          ? null
          : BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: rgb(0xFFFFFF, .9), width: 1),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FflLabel(
            topic,
            fflText(
              15,
              selected ? 0xFFFFFF : 0x1F1F1F,
              weight: FontWeight.w500,
              factor: s,
            ),
            lines: 1,
          ),
          if (selected) ...[
            const SizedBox(width: 6),
            FflLive(
              host: host,
              builder: (f, child) => Transform.scale(
                scale: e.zoom(
                  FflEngine.checkKey(topic),
                  const FflSpring(14, 320),
                ),
                child: child,
              ),
              child: FflIcon(
                'checkmark-circle-outline',
                17,
                rgb(0xFFFFFF),
                factor: s,
              ),
            ),
          ],
        ],
      ),
    );
    final button = Semantics(
      button: true,
      selected: selected,
      label: topic,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: e.generating
            ? null
            : () => host.act((e, now) => e.toggleTopic(now, topic)),
        child: face,
      ),
    );
    return FflLive(
      host: host,
      builder: (f, child) {
        if (!e.chipFrame(topic, _chip)) return const SizedBox();
        final fade = more < 0
            ? 1.0
            : e.entering('more', .26, delay: more * .04);
        return Positioned(
          left: _chip.x,
          top: _chip.y,
          width: _chip.width,
          height: 40,
          child: Opacity(opacity: clamp01(fade), child: child),
        );
      },
      child: button,
    );
  }

  Widget _add() {
    final Widget child;
    if (e.addingTopic) {
      child = CustomPaint(
        foregroundPainter: const _DashedPill(),
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          alignment: Alignment.centerLeft,
          child: EditableText(
            controller: _field,
            focusNode: _focus,
            autofocus: true,
            readOnly: e.generating,
            style: fflText(15, 0x1E6FEF, factor: s),
            cursorColor: rgb(0x1E6FEF),
            backgroundCursorColor: rgb(0x7DA3E8),
            textScaler: TextScaler.noScaling,
            textInputAction: TextInputAction.done,
            onChanged: (text) =>
                host.act((e, now) => e.setCustomTopic(now, text)),
            onSubmitted: (_) {
              host.act((e, now) => e.addTopic(now));
              _field.clear();
            },
          ),
        ),
      );
    } else {
      child = Semantics(
        button: true,
        label: 'Add your own topic',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: e.generating
              ? null
              : () => host.act((e, now) => e.beginAddingTopic(now)),
          child: CustomPaint(
            foregroundPainter: const _DashedPill(),
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FflIcon('add', 17, rgb(0x1E6FEF), factor: s),
                  const SizedBox(width: 6),
                  FflLabel(
                    'Add yours',
                    fflText(15, 0x1E6FEF, weight: FontWeight.w500, factor: s),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return FflLive(
      host: host,
      builder: (f, child) {
        if (!e.chipFrame(FflEngine.chipKeyAdd, _chip)) return const SizedBox();
        return Positioned(
          left: _chip.x,
          top: _chip.y,
          width: _chip.width,
          height: 40,
          child: child!,
        );
      },
      child: child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final f = host.frame;
    final sheetHeight = f.height - (f.insetTop + 3 > 40 ? f.insetTop + 3 : 40);
    final count = e.selected.length;
    final band = count == 0
        ? 'Random book summary'
        : '$count ${count == 1 ? 'topic' : 'topics'} selected';
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: FflLabel(
              'Select Topics',
              fflText(
                20,
                0x111111,
                weight: FontWeight.w600,
                tracking: -.3,
                factor: s,
              ),
            ),
          ),
          const SizedBox(height: 6),
          FflLabel(
            'Choose topics for your book summary, or select none for a random book',
            fflText(13, 0x555555, lineHeight: 17, factor: s),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: f.width - 36,
            height: e.chipHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [for (final t in e.topicItems) _topic(t), _add()],
            ),
          ),
        ],
      ),
    );
    final sheet = ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
      child: Container(
        height: sheetHeight,
        color: rgb(0xF6F6F6),
        child: Column(
          children: [
            Expanded(
              child: host.scrollable(
                FflScroller.topics,
                SingleChildScrollView(
                  controller: host.controller(FflScroller.topics),
                  physics: const FflScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  child: content,
                ),
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              color: rgb(0xEFEDF5),
              child: FflLabel(
                band,
                fflText(13, 0x6A6A6A, factor: s),
                align: TextAlign.center,
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(18, 14, 18, f.insetBottom + 10),
              child: FflButton(
                title: e.generating ? 'Generating…' : 'Generate',
                busy: e.generating,
                disabled: e.generating,
                factor: s,
                reduced: f.reduced,
                onTap: () => host.act((e, now) => e.generate(now)),
              ),
            ),
          ],
        ),
      ),
    );
    return FflLive(
      host: host,
      builder: (f, child) {
        final slide = f.reduced ? 0.0 : (1 - f.sheetProgress) * f.height;
        final fade = f.reduced ? f.sheetProgress : 1.0;
        return Opacity(
          opacity: clamp01(fade),
          child: Transform.translate(offset: Offset(0, slide), child: child),
        );
      },
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: 'Dismiss topic selection',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => host.act((e, now) => e.closeTopics(now)),
                child: ColoredBox(color: rgb(0, .22)),
              ),
            ),
          ),
          Positioned(left: 0, right: 0, bottom: e.keyboardHeight, child: sheet),
        ],
      ),
    );
  }
}

/// `borderWidth: 1.5, borderStyle: 'dashed'` in blue on a 40 pt pill.
class _DashedPill extends CustomPainter {
  const _DashedPill();

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(.75),
      const Radius.circular(20),
    );
    final paint = Paint()
      ..color = rgb(0x1E6FEF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in (Path()..addRRect(shape)).computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, d + 4.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill oldDelegate) => false;
}

/// The notice: a short message on a white card over a dimmed screen.
class FflNotice extends StatelessWidget {
  const FflNotice(this.host, {super.key});
  final FflHost host;

  @override
  Widget build(BuildContext context) {
    final e = host.engine;
    final f = host.frame;
    final s = host.typeScale;
    final cardMax = f.height - f.insetTop - 48;
    final room = cardMax - 44 - 16 - 52 > 0 ? cardMax - 44 - 16 - 52 : 0.0;
    return FflLive(
      host: host,
      builder: (f, child) =>
          Opacity(opacity: clamp01(f.noticeProgress), child: child),
      child: Stack(
        children: [
          Positioned.fill(child: ColoredBox(color: rgb(0, .3))),
          Center(
            child: Container(
              width: f.width - 48,
              padding: const EdgeInsets.all(22),
              decoration: fflSurface(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: room),
                    child: host.scrollable(
                      FflScroller.notice,
                      SingleChildScrollView(
                        controller: host.controller(FflScroller.notice),
                        physics: const FflScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: FflImage(
                                FflData.features[e.feature].art,
                                116,
                                116,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FflLabel(
                              'Made for a little curiosity.',
                              fflText(
                                20,
                                0x111111,
                                weight: FontWeight.w600,
                                factor: s,
                              ),
                              align: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            FflLabel(
                              e.notice ?? '',
                              fflText(15, 0x2A2A2A, lineHeight: 22, factor: s),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FflButton(
                    title: 'Got it',
                    factor: s,
                    reduced: f.reduced,
                    onTap: () => host.act((e, now) => e.closeNotice(now)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
