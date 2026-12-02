import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'block.dart';
import 'gallery_screen.dart' show galleryRoute;
import 'theme.dart';
import 'tree.dart';
import 'widgets.dart';

/// Pushes [block] on its own screen.
Future<void> openBlock(
  BuildContext context,
  Block block, {
  GalleryTree? tree,
}) => Navigator.of(context).push<void>(
  galleryRoute<void>(
    RouteSettings(name: block.slug),
    (context) => DemoScreen(block: block, tree: tree),
  ),
);

/// Puts [block] in place of the block on screen, so jumping between blocks never grows the stack.
void _replaceBlock(BuildContext context, Block block, GalleryTree tree) {
  Navigator.of(context).pushReplacement<void, void>(
    PageRouteBuilder<void>(
      settings: RouteSettings(name: block.slug),
      transitionDuration: const Duration(milliseconds: 220),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, _, _) => DemoScreen(block: block, tree: tree),
      transitionsBuilder: (context, animation, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      ),
    ),
  );
}

/// One block on the whole screen, with nothing of the gallery over it but a small handle on the
/// right edge. On iOS, swipe in from the left edge to go back (Android uses the system back);
/// swipe in from the right edge, or tap the handle, for the block menu.
class DemoScreen extends StatefulWidget {
  const DemoScreen({super.key, required this.block, this.tree});

  final Block block;

  /// The tree the menu shows; the registry's when null.
  final GalleryTree? tree;

  @override
  State<DemoScreen> createState() => _DemoScreenState();
}

class _DemoScreenState extends State<DemoScreen>
    with SingleTickerProviderStateMixin {
  late final _menu = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  /// How far a drag has to go before it opens or closes the menu by itself.
  static const _flick = 320.0;

  GalleryTree get _tree => widget.tree ?? GalleryTree.registry;

  late final Widget _demo = ColoredBox(
    color: GalleryColors.background,
    child: SizedBox.expand(child: widget.block.demo()),
  );

  @override
  void initState() {
    super.initState();
    _menu.addStatusListener((_) => setState(() {}));
  }

  @override
  void dispose() {
    _menu.dispose();
    super.dispose();
  }

  double _width(BuildContext context) =>
      math.min(MediaQuery.sizeOf(context).width * 0.82, 360);

  bool get _shown => _menu.value > 0 || _menu.isAnimating;

  void _open() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      _menu.value = 1;
    } else {
      _menu.animateTo(1, curve: Curves.easeOutCubic);
    }
  }

  void _close() {
    FocusManager.instance.primaryFocus?.unfocus();
    if (MediaQuery.disableAnimationsOf(context)) {
      _menu.value = 0;
    } else {
      _menu.animateBack(0, curve: Curves.easeOutCubic);
    }
  }

  void _drag(DragUpdateDetails details) {
    _menu.value -= details.primaryDelta! / _width(context);
  }

  void _settle(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    if (velocity < -_flick) {
      _open();
    } else if (velocity > _flick) {
      _close();
    } else if (_menu.value > 0.4) {
      _open();
    } else {
      _close();
    }
  }

  void _pick(Block block) {
    if (block.slug == widget.block.slug) {
      _close();
      return;
    }
    _replaceBlock(context, block, _tree);
  }

  void _home() {
    _close();
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final width = _width(context);
    final palette = GalleryPalette.of(context);
    void back() => Navigator.of(context).maybePop();
    return PopScope(
      canPop: !_shown,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          // While the menu is open the block keeps its layout (the menu's keyboard is not the
          // block's) and leaves the screen reader to the menu.
          ExcludeSemantics(
            excluding: _shown,
            child: MediaQuery(
              data: _shown
                  ? MediaQuery.of(context).removeViewInsets(removeBottom: true)
                  : MediaQuery.of(context),
              child: _demo,
            ),
          ),
          if (defaultTargetPlatform == TargetPlatform.iOS)
            GalleryEdgeBack(onBack: back, label: 'Back to gallery'),
          // The right-edge strip: drag it to the left for the menu. Nothing else of the block is
          // covered, so a block's own gestures get every other touch.
          Positioned(
            right: 0,
            top: padding.top,
            bottom: padding.bottom,
            width: 20,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onHorizontalDragStart: (_) =>
                  FocusManager.instance.primaryFocus?.unfocus(),
              onHorizontalDragUpdate: _drag,
              onHorizontalDragEnd: _settle,
            ),
          ),
          Positioned(
            right: 0,
            top:
                padding.top +
                (MediaQuery.sizeOf(context).height - padding.vertical) * 0.5 -
                30,
            width: 20,
            height: 60,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 150),
              opacity: _shown ? 0 : 1,
              child: Semantics(
                button: true,
                label: 'Open block menu',
                hint: 'Lists the other blocks',
                onTap: _open,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: _open,
                  onHorizontalDragUpdate: _drag,
                  onHorizontalDragEnd: _settle,
                  child: const Align(
                    alignment: Alignment(0.3, 0),
                    child: _Handle(),
                  ),
                ),
              ),
            ),
          ),
          if (_shown)
            AnimatedBuilder(
              animation: _menu,
              builder: (context, menu) {
                final t = _menu.value;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    Semantics(
                      label: 'Close block menu',
                      button: true,
                      onTap: _close,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: _close,
                        onHorizontalDragUpdate: _drag,
                        onHorizontalDragEnd: _settle,
                        child: ColoredBox(
                          color: Color.fromRGBO(
                            0,
                            0,
                            0,
                            (palette.isDark ? 0.55 : 0.32) * t,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: 0,
                      bottom: 0,
                      right: -(1 - t) * (width + 24),
                      width: width,
                      child: menu!,
                    ),
                  ],
                );
              },
              child: GestureDetector(
                onHorizontalDragUpdate: _drag,
                onHorizontalDragEnd: _settle,
                child: _BlockMenu(
                  tree: _tree,
                  current: widget.block,
                  onPick: _pick,
                  onClose: _close,
                  onHome: _home,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A small pill on the right edge, readable over any block: dark with a light rim.
class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 40,
    decoration: BoxDecoration(
      color: const Color(0x73000000),
      borderRadius: BorderRadius.circular(2.5),
      border: Border.all(color: const Color(0x66ffffff), width: 0.5),
    ),
  );
}

/// The block menu: search across every block, and the current parent's tree with the current
/// category open and the block on screen marked with the gradient.
class _BlockMenu extends StatefulWidget {
  const _BlockMenu({
    required this.tree,
    required this.current,
    required this.onPick,
    required this.onClose,
    required this.onHome,
  });

  final GalleryTree tree;
  final Block current;
  final ValueChanged<Block> onPick;
  final VoidCallback onClose;
  final VoidCallback onHome;

  @override
  State<_BlockMenu> createState() => _BlockMenuState();
}

class _BlockMenuState extends State<_BlockMenu> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _currentKey = GlobalKey();
  late final GalleryChild? _child = widget.tree.childOf(widget.current);
  late final _open = <String>{?_child?.id};
  String _query = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = _currentKey.currentContext;
      if (context != null && context.mounted) {
        Scrollable.ensureVisible(context, alignment: 0.4);
      }
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _toggle(String id) => setState(() {
    if (!_open.remove(id)) _open.add(id);
  });

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final padding = MediaQuery.paddingOf(context);
    final insets = MediaQuery.viewInsetsOf(context);
    final parent = _child?.parent;
    final bottom = math.max(padding.bottom, insets.bottom) + 24;
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: 'Block menu',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.background,
          border: Border(left: BorderSide(color: palette.hairline, width: 0.5)),
          boxShadow: [
            BoxShadow(
              color: Color.fromRGBO(0, 0, 0, palette.isDark ? 0.5 : 0.14),
              blurRadius: 30,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, padding.top + 14, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GalleryPressable(
                          label: 'All blocks',
                          hint: 'Returns to the gallery',
                          onTap: widget.onHome,
                          builder: (context, pressed) => AnimatedOpacity(
                            duration: const Duration(milliseconds: 90),
                            opacity: pressed ? 0.5 : 1,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GalleryChevron(
                                    color: palette.secondary,
                                    turns: 0.5,
                                    size: 10,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'All blocks',
                                    style: galleryText(
                                      13,
                                      palette.secondary,
                                      weight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Semantics(
                          header: true,
                          child: Text(
                            parent?.name ?? 'Blocks',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: galleryText(
                              24,
                              palette.ink,
                              weight: FontWeight.w700,
                              spacing: -0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GalleryPressable(
                    label: 'Close block menu',
                    onTap: widget.onClose,
                    builder: (context, pressed) => SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: AnimatedOpacity(
                          duration: const Duration(milliseconds: 90),
                          opacity: pressed ? 0.5 : 1,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: palette.field,
                              shape: BoxShape.circle,
                            ),
                            child: CustomPaint(
                              painter: _CrossPainter(palette.secondary),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: GallerySearchField(
                controller: _search,
                focusNode: _focus,
                height: 40,
                onChanged: (query) => setState(() => _query = query.trim()),
                onClear: () {
                  _search.clear();
                  setState(() => _query = '');
                },
              ),
            ),
            Expanded(
              child: _query.isEmpty
                  ? _tree(palette, parent, bottom)
                  : _results(palette, bottom),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tree(GalleryPalette palette, GalleryParent? parent, double bottom) {
    final children = parent?.children ?? const <GalleryChild>[];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final child in children) ...[
            _ChildHeader(
              child: child,
              open: _open.contains(child.id),
              onTap: () => _toggle(child.id),
            ),
            if (_open.contains(child.id)) ...[
              for (var i = 0; i < child.blocks.length; i++)
                GalleryBlockRow(
                  key: child.blocks[i].slug == widget.current.slug
                      ? _currentKey
                      : ValueKey(child.blocks[i].slug),
                  block: child.blocks[i],
                  first: i == 0,
                  last: i == child.blocks.length - 1,
                  current: child.blocks[i].slug == widget.current.slug,
                  compact: true,
                  onTap: () => widget.onPick(child.blocks[i]),
                ),
              const SizedBox(height: 10),
            ],
          ],
        ],
      ),
    );
  }

  Widget _results(GalleryPalette palette, double bottom) {
    final found = widget.tree.search(_query);
    if (found.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
        child: Text(
          'No matching blocks',
          style: galleryText(15, palette.secondary),
        ),
      );
    }
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(16, 4, 16, bottom),
      itemCount: found.length,
      itemBuilder: (context, i) {
        final block = found[i];
        return GalleryBlockRow(
          key: ValueKey(block.slug),
          block: block,
          first: i == 0,
          last: i == found.length - 1,
          current: block.slug == widget.current.slug,
          compact: true,
          detail: widget.tree.childOf(block)?.name ?? block.category,
          onTap: () => widget.onPick(block),
        );
      },
    );
  }
}

class _ChildHeader extends StatelessWidget {
  const _ChildHeader({
    required this.child,
    required this.open,
    required this.onTap,
  });

  final GalleryChild child;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final count = child.blocks.length;
    return GalleryPressable(
      label: '${child.name}, $count ${count == 1 ? 'block' : 'blocks'}',
      hint: open ? 'Collapses the category' : 'Expands the category',
      onTap: onTap,
      builder: (context, pressed) => AnimatedOpacity(
        duration: const Duration(milliseconds: 90),
        opacity: pressed ? 0.5 : 1,
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Flexible(
                        child: Text(
                          child.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: galleryText(
                            16,
                            palette.ink,
                            weight: FontWeight.w600,
                            spacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text('$count', style: galleryText(13, palette.secondary)),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                AnimatedRotation(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOut,
                  turns: open ? 0.25 : 0,
                  child: GalleryChevron(color: palette.secondary, size: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CrossPainter extends CustomPainter {
  _CrossPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const d = 4.5;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(c + const Offset(-d, -d), c + const Offset(d, d), paint)
      ..drawLine(c + const Offset(d, -d), c + const Offset(-d, d), paint);
  }

  @override
  bool shouldRepaint(_CrossPainter old) => old.color != color;
}
