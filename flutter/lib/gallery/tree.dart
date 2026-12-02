import 'block.dart';
import 'registry.dart';

/// A child category with this app's blocks in it.
class GalleryChild {
  GalleryChild(this.parent, this.id, this.name, this.blocks);

  final GalleryParent parent;
  final String id;
  final String name;
  final List<Block> blocks;
}

/// A parent category (Controls, Content, …) with the children that have blocks in this app.
class GalleryParent {
  GalleryParent(this.id, this.name);

  final String id;
  final String name;
  final children = <GalleryChild>[];

  int get count => children.fold(0, (sum, child) => sum + child.blocks.length);
}

/// The registry laid out as the website's tree: parent → child → blocks. Categories without blocks
/// in this app are left out, and so are parents that end up empty.
class GalleryTree {
  GalleryTree._(this.blocks, this.parents, this._childOf);

  factory GalleryTree.of(List<Block> blocks) {
    final byTitle = <String, List<Block>>{};
    for (final block in blocks) {
      byTitle.putIfAbsent(block.category, () => []).add(block);
    }
    final parents = <GalleryParent>[];
    final childOf = <String, GalleryChild>{};
    void add(GalleryParent parent, String id, String name, String title) {
      final list = byTitle.remove(title);
      if (list == null) return;
      final child = GalleryChild(parent, id, name, list);
      parent.children.add(child);
      for (final block in list) {
        childOf[block.slug] = child;
      }
    }

    for (final group in blockCategoryGroups) {
      final parent = GalleryParent(group.id, group.name);
      for (final category in group.categories) {
        add(parent, category.id, category.name, category.title);
      }
      if (parent.children.isNotEmpty) parents.add(parent);
    }
    // A category the tree does not know yet still shows, under its own parent at the end.
    if (byTitle.isNotEmpty) {
      final other = GalleryParent('more', 'More');
      for (final title in byTitle.keys.toList()) {
        add(other, title.toLowerCase(), title, title);
      }
      parents.add(other);
    }
    return GalleryTree._(blocks, parents, childOf);
  }

  static GalleryTree? _registry;

  /// The tree of the generated registry, built once.
  static GalleryTree get registry =>
      _registry ??= GalleryTree.of(blockRegistry);

  final List<Block> blocks;
  final List<GalleryParent> parents;
  final Map<String, GalleryChild> _childOf;

  GalleryChild? childOf(Block block) => _childOf[block.slug];

  /// Blocks whose name, slug, category or description holds [query], name matches first.
  List<Block> search(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final byName = <Block>[];
    final bySpec = <Block>[];
    for (final block in blocks) {
      if (block.name.toLowerCase().contains(q) ||
          block.slug.contains(q.replaceAll(' ', '-'))) {
        byName.add(block);
      } else if (block.category.toLowerCase().contains(q) ||
          (_childOf[block.slug]?.name.toLowerCase().contains(q) ?? false) ||
          block.spec.toLowerCase().contains(q)) {
        bySpec.add(block);
      }
    }
    return [...byName, ...bySpec];
  }
}
