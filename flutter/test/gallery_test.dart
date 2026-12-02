import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/gallery/gallery_screen.dart';
import 'package:native_cook_free_flutter/gallery/registry.dart';
import 'package:native_cook_free_flutter/main.dart';

void main() {
  testWidgets('the gallery builds and lists the registry', (tester) async {
    await tester.pumpWidget(const NativeCookFree());
    await tester.pumpAndSettle();

    expect(find.text('Native Cook'), findsOneWidget);
    expect(find.text('Search Flutter blocks'), findsOneWidget);
    if (blockRegistry.isEmpty) {
      expect(find.text('No matching blocks'), findsOneWidget);
    } else {
      final first = GalleryTree.registry.parents.first.children.first;
      expect(find.text(first.blocks.first.name), findsWidgets);
    }
  });

  test('every block has its own slug', () {
    final slugs = blockRegistry.map((block) => block.slug).toList();
    expect(slugs.toSet().length, slugs.length);
  });
}
