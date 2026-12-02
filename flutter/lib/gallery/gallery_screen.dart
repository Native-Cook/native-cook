import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'block.dart';
import 'block_screen.dart';
import 'theme.dart';
import 'tree.dart';
import 'widgets.dart';

export 'block_screen.dart' show DemoScreen, openBlock;
export 'theme.dart' show GalleryColors, GalleryPalette, galleryGradient;
export 'tree.dart' show GalleryTree;

/// The app's page transition: a screen slides in from the trailing edge, as in the Swift app.
PageRoute<T> galleryRoute<T>(RouteSettings settings, WidgetBuilder builder) =>
    PageRouteBuilder<T>(
      settings: settings,
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, _, _) => builder(context),
      transitionsBuilder: (context, animation, _, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: animation, curve: Curves.easeInOut)),
        child: child,
      ),
    );

/// The blocks a category shows on the home screen before "See all".
const _sectionRows = 4;

/// Every block in this app, as the website's tree: parent chips, then each child category with
/// its first blocks. A row opens the block on its own screen; a category opens its full list.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, required this.tier, this.blocks});

  /// "Free" or "Pro", shown under the title.
  final String tier;

  /// The blocks to list; the registry when null.
  final List<Block>? blocks;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen>
    with SingleTickerProviderStateMixin {
  final _search = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _topKey = GlobalKey();
  late GalleryTree _tree = _treeFor(widget.blocks);
  String _query = '';

  /// The selected parent's id; null is All.
  String? _parent;
  int _direction = 0;
  late final _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );

  static GalleryTree _treeFor(List<Block>? blocks) =>
      blocks == null ? GalleryTree.registry : GalleryTree.of(blocks);

  @override
  void didUpdateWidget(GalleryScreen old) {
    super.didUpdateWidget(old);
    if (old.blocks != widget.blocks) _tree = _treeFor(widget.blocks);
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    _scroll.dispose();
    _swap.dispose();
    super.dispose();
  }

  void _select(String? parent) {
    if (parent == _parent) return;
    final ids = [null, ..._tree.parents.map((p) => p.id)];
    final direction = (ids.indexOf(parent) - ids.indexOf(_parent)).sign;
    setState(() {
      _parent = parent;
      _direction = direction;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _swap.value = 1;
    } else {
      _swap.forward(from: 0);
    }
    // Keep the chips where they are when they are stuck under the top, so the new sections start
    // right under them.
    final top = _topKey.currentContext?.size?.height;
    if (top != null && _scroll.hasClients && _scroll.offset > top) {
      _scroll.jumpTo(top);
    }
  }

  void _clear() {
    _search.clear();
    setState(() => _query = '');
  }

  void _open(Block block) {
    _focus.unfocus();
    openBlock(context, block, tree: _tree);
  }

  void _openCategory(GalleryChild child) {
    _focus.unfocus();
    Navigator.of(context).push<void>(
      galleryRoute<void>(
        RouteSettings(name: 'category/${child.id}'),
        (context) => CategoryScreen(child: child, tree: _tree),
      ),
    );
  }

  List<Widget Function()> _sections() {
    final parents = _parent == null
        ? _tree.parents
        : _tree.parents.where((p) => p.id == _parent);
    final items = <Widget Function()>[];
    var firstParent = true;
    for (final parent in parents) {
      if (_parent == null) {
        final top = firstParent ? 8.0 : 36.0;
        items.add(
          () => Padding(
            padding: EdgeInsets.fromLTRB(20, top, 20, 0),
            child: Semantics(header: true, child: GalleryOverline(parent.name)),
          ),
        );
      }
      firstParent = false;
      var firstChild = true;
      for (final child in parent.children) {
        final top = firstChild ? (_parent == null ? 10.0 : 8.0) : 28.0;
        firstChild = false;
        items.add(
          () => Padding(
            padding: EdgeInsets.fromLTRB(16, top, 16, 0),
            child: _SectionHeader(
              name: child.name,
              count: child.blocks.length,
              onTap: () => _openCategory(child),
            ),
          ),
        );
        final shown = child.blocks.take(_sectionRows).toList();
        final more = child.blocks.length > _sectionRows;
        for (var i = 0; i < shown.length; i++) {
          final block = shown[i];
          items.add(
            () => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GalleryBlockRow(
                key: ValueKey(block.slug),
                block: block,
                first: i == 0,
                last: !more && i == shown.length - 1,
                onTap: () => _open(block),
              ),
            ),
          );
        }
        if (more) {
          items.add(
            () => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GallerySeeAllRow(
                count: child.blocks.length,
                name: child.name,
                onTap: () => _openCategory(child),
              ),
            ),
          );
        }
      }
    }
    return items;
  }

  List<Widget Function()> _results() {
    final found = _tree.search(_query);
    if (found.isEmpty) return [() => const _NoMatch()];
    return [
      () => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: GalleryOverline(
          '${found.length} ${found.length == 1 ? 'result' : 'results'}',
        ),
      ),
      for (var i = 0; i < found.length; i++)
        () => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: GalleryBlockRow(
            key: ValueKey(found[i].slug),
            block: found[i],
            first: i == 0,
            last: i == found.length - 1,
            detail: _detail(found[i]),
            onTap: () => _open(found[i]),
          ),
        ),
    ];
  }

  String _detail(Block block) {
    final child = _tree.childOf(block)?.name ?? block.category;
    return block.spec.isEmpty ? child : '$child · ${block.spec}';
  }

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final padding = MediaQuery.paddingOf(context);
    final all = _tree.blocks;
    final searching = _query.isNotEmpty;
    final content = all.isEmpty
        ? <Widget Function()>[() => const _Empty()]
        : searching
        ? _results()
        : _sections();
    final count = '${all.length} ${all.length == 1 ? 'block' : 'blocks'}';
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.overlay,
      child: ColoredBox(
        color: palette.background,
        child: Stack(
          children: [
            Column(
              children: [
                SizedBox(height: padding.top),
                Expanded(
                  child: CustomScrollView(
                    controller: _scroll,
                    // Not clipped, so the title's glow can spread under the status bar; the strip
                    // below covers whatever scrolls up there.
                    clipBehavior: Clip.none,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          key: _topKey,
                          padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const GalleryLargeTitle('Native Cook'),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${widget.tier} · Flutter · $count',
                                      style: galleryText(13, palette.secondary),
                                    ),
                                  ],
                                ),
                              ),
                              if (all.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                GallerySearchField(
                                  controller: _search,
                                  focusNode: _focus,
                                  placeholder: 'Search Flutter blocks',
                                  onChanged: (query) =>
                                      setState(() => _query = query.trim()),
                                  onClear: _clear,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      if (all.isNotEmpty && !searching)
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _ChipsDelegate(
                            parents: _tree.parents,
                            selected: _parent,
                            palette: palette,
                            onSelect: _select,
                          ),
                        ),
                      SliverPadding(
                        padding: EdgeInsets.only(
                          bottom:
                              math.max(
                                padding.bottom,
                                MediaQuery.viewInsetsOf(context).bottom,
                              ) +
                              40,
                        ),
                        sliver: SliverList.builder(
                          itemCount: content.length,
                          itemBuilder: (context, index) => searching
                              ? content[index]()
                              : _Swap(
                                  animation: _swap,
                                  direction: _direction,
                                  child: content[index](),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: padding.top,
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _scroll,
                  builder: (context, _) {
                    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
                    return ColoredBox(
                      color: palette.background.withValues(
                        alpha: (offset / 16).clamp(0.0, 1.0),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sections fade in and slide a little from the side of the chip that was picked.
class _Swap extends StatelessWidget {
  const _Swap({
    required this.animation,
    required this.direction,
    required this.child,
  });

  final AnimationController animation;
  final int direction;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
    return FadeTransition(
      opacity: curved,
      child: AnimatedBuilder(
        animation: curved,
        builder: (context, child) => Transform.translate(
          offset: Offset(direction * 24 * (1 - curved.value), 0),
          child: child,
        ),
        child: child,
      ),
    );
  }
}

class _ChipsDelegate extends SliverPersistentHeaderDelegate {
  _ChipsDelegate({
    required this.parents,
    required this.selected,
    required this.palette,
    required this.onSelect,
  });

  final List<GalleryParent> parents;
  final String? selected;
  final GalleryPalette palette;
  final ValueChanged<String?> onSelect;

  static const _height = 60.0;

  @override
  double get minExtent => _height;

  @override
  double get maxExtent => _height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) =>
      DecoratedBox(
        decoration: BoxDecoration(
          color: palette.background,
          border: Border(
            bottom: BorderSide(
              color: overlaps ? palette.hairline : const Color(0x00000000),
              width: 0.5,
            ),
          ),
        ),
        child: _Chips(parents: parents, selected: selected, onSelect: onSelect),
      );

  @override
  bool shouldRebuild(_ChipsDelegate old) =>
      old.selected != selected ||
      old.parents != parents ||
      old.palette != palette ||
      old.onSelect != onSelect;
}

class _Chips extends StatefulWidget {
  const _Chips({
    required this.parents,
    required this.selected,
    required this.onSelect,
  });

  final List<GalleryParent> parents;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  State<_Chips> createState() => _ChipsState();
}

class _ChipsState extends State<_Chips> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Scrolls the row (only the row) so the picked chip sits in its middle.
  void _centre(BuildContext chip) {
    final box = chip.findRenderObject() as RenderBox?;
    final list = context.findRenderObject() as RenderBox?;
    if (box == null || list == null || !_controller.hasClients) return;
    final centre = box
        .localToGlobal(box.size.center(Offset.zero), ancestor: list)
        .dx;
    final position = _controller.position;
    final target = (_controller.offset + centre - list.size.width / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final chips = <(String?, String)>[
      (null, 'All'),
      for (final parent in widget.parents) (parent.id, parent.name),
    ];
    return ListView.separated(
      controller: _controller,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      itemCount: chips.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, index) {
        final (id, name) = chips[index];
        return Builder(
          builder: (chip) => _Chip(
            name: name,
            selected: id == widget.selected,
            onTap: () {
              widget.onSelect(id);
              _centre(chip);
            },
          ),
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    const duration = Duration(milliseconds: 200);
    return GalleryPressable(
      label: name,
      hint: name == 'All'
          ? 'Shows every category'
          : 'Shows the $name categories',
      selected: selected,
      onTap: onTap,
      builder: (context, pressed) => AnimatedOpacity(
        duration: const Duration(milliseconds: 90),
        opacity: pressed ? 0.6 : 1,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOut,
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? palette.ink
                    : palette.ink.withValues(alpha: 0),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? palette.ink : palette.outline,
                  width: 1,
                ),
              ),
              child: AnimatedDefaultTextStyle(
                duration: duration,
                style: galleryText(
                  15,
                  selected ? palette.background : palette.ink,
                  weight: selected ? FontWeight.w600 : FontWeight.w500,
                  spacing: -0.2,
                ),
                child: Text(name),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: -7,
              height: 2,
              child: AnimatedOpacity(
                duration: duration,
                opacity: selected ? 1 : 0,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(1)),
                    gradient: LinearGradient(colors: galleryGradient),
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

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.name,
    required this.count,
    required this.onTap,
  });

  final String name;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    return GalleryPressable(
      label: '$name, $count ${count == 1 ? 'block' : 'blocks'}',
      hint: 'Opens the category',
      onTap: onTap,
      builder: (context, pressed) => AnimatedOpacity(
        duration: const Duration(milliseconds: 90),
        opacity: pressed ? 0.5 : 1,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: galleryText(
                          20,
                          palette.ink,
                          weight: FontWeight.w700,
                          spacing: -0.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('$count', style: galleryText(15, palette.secondary)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              GalleryChevron(color: palette.secondary, size: 13),
            ],
          ),
        ),
      ),
    );
  }
}

/// Every block of one child category, under the parent's name.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key, required this.child, required this.tree});

  final GalleryChild child;
  final GalleryTree tree;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  final _scroll = ScrollController();
  bool _scrolled = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final scrolled = _scroll.offset > 56;
      if (scrolled != _scrolled) setState(() => _scrolled = scrolled);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    final padding = MediaQuery.paddingOf(context);
    final child = widget.child;
    final blocks = child.blocks;
    void back() => Navigator.of(context).maybePop();
    const bar = 44.0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.overlay,
      child: ColoredBox(
        color: palette.background,
        child: Stack(
          children: [
            CustomScrollView(
              controller: _scroll,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      padding.top + bar + 12,
                      20,
                      20,
                    ),
                    child: GalleryLargeTitle(
                      child.name,
                      overline: child.parent.name,
                    ),
                  ),
                ),
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, padding.bottom + 40),
                  sliver: SliverList.builder(
                    itemCount: blocks.length,
                    itemBuilder: (context, i) => GalleryBlockRow(
                      key: ValueKey(blocks[i].slug),
                      block: blocks[i],
                      first: i == 0,
                      last: i == blocks.length - 1,
                      onTap: () =>
                          openBlock(context, blocks[i], tree: widget.tree),
                    ),
                  ),
                ),
              ],
            ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: padding.top + bar,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: EdgeInsets.only(top: padding.top),
                decoration: BoxDecoration(
                  color: _scrolled
                      ? palette.background
                      : palette.background.withValues(alpha: 0),
                  border: Border(
                    bottom: BorderSide(
                      color: _scrolled
                          ? palette.hairline
                          : const Color(0x00000000),
                      width: 0.5,
                    ),
                  ),
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    AnimatedOpacity(
                      duration: const Duration(milliseconds: 180),
                      opacity: _scrolled ? 1 : 0,
                      child: ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 120),
                          child: Text(
                            child.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: galleryText(
                              17,
                              palette.ink,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: GalleryPressable(
                        label: 'Back',
                        hint: 'Returns to Native Cook',
                        onTap: back,
                        builder: (context, pressed) => AnimatedOpacity(
                          duration: const Duration(milliseconds: 90),
                          opacity: pressed ? 0.5 : 1,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 8, 16, 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GalleryChevron(
                                  color: palette.ink,
                                  turns: 0.5,
                                  size: 18,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Native Cook',
                                  style: galleryText(17, palette.ink),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (defaultTargetPlatform == TargetPlatform.iOS)
              GalleryEdgeBack(onBack: back, label: 'Back to Native Cook'),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final palette = GalleryPalette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'No blocks yet',
            style: galleryText(17, palette.ink, weight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          Text(
            'Add the first one from the repository root, then build again:',
            style: galleryText(15, palette.secondary),
          ),
          const SizedBox(height: 12),
          Text(
            'npm run new -- <category> <slug>',
            style: galleryMono(13, palette.ink),
          ),
        ],
      ),
    );
  }
}

class _NoMatch extends StatelessWidget {
  const _NoMatch();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
    child: Text(
      'No matching blocks',
      style: galleryText(15, GalleryPalette.of(context).secondary),
    ),
  );
}
