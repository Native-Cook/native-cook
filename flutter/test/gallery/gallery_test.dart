import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/gallery/block.dart';
import 'package:native_cook_free_flutter/gallery/gallery_screen.dart';
import 'package:native_cook_free_flutter/gallery/registry.dart';
import 'package:native_cook_free_flutter/main.dart';

const _tier = 'Free';

Widget _demo(String label) => Center(child: Text('demo: $label'));

final _blocks = <Block>[
  Block(
    'orbit-button',
    'Orbit Button',
    'Buttons',
    'A button with a moon.',
    () => _demo('orbit'),
  ),
  Block('pulse-button', 'Pulse Button', 'Buttons', '', () => _demo('pulse')),
  Block(
    'ring-loader',
    'Ring Loader',
    'Progress',
    'A ring that fills.',
    () => _demo('ring'),
  ),
];

final _manyButtons = <Block>[
  for (var i = 1; i <= 6; i++)
    Block('button-$i', 'Button $i', 'Buttons', 'Number $i.', () => _demo('$i')),
];

Widget _app(List<Block> blocks) => WidgetsApp(
  color: GalleryColors.background,
  textStyle: const TextStyle(color: GalleryColors.text, fontSize: 16),
  pageRouteBuilder: galleryRoute,
  home: GalleryScreen(tier: _tier, blocks: blocks),
);

/// A phone-sized screen, tall enough that the test lists fit without scrolling.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1290, 3000);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

double _y(WidgetTester tester, String text) =>
    tester.getTopLeft(find.text(text)).dy;

void main() {
  testWidgets('the app opens on the gallery of the registry', (tester) async {
    await tester.pumpWidget(const NativeCookFree());
    await tester.pump();

    expect(find.text('Native Cook'), findsOneWidget);
    final count = blockRegistry.length;
    expect(
      find.text('$_tier · Flutter · $count ${count == 1 ? 'block' : 'blocks'}'),
      findsOneWidget,
    );
    expect(find.text('All'), findsOneWidget);
    final tree = GalleryTree.registry;
    if (tree.parents.isNotEmpty) {
      final first = tree.parents.first;
      expect(find.text(first.name.toUpperCase()), findsOneWidget);
      expect(find.text(first.children.first.blocks.first.name), findsOneWidget);
    }
  });

  test(
    'the registry tree holds every block once, without empty categories',
    () {
      final tree = GalleryTree.registry;
      final listed = [
        for (final parent in tree.parents)
          for (final child in parent.children) ...child.blocks,
      ];
      expect(listed.length, blockRegistry.length);
      expect(listed.map((b) => b.slug).toSet().length, blockRegistry.length);
      for (final parent in tree.parents) {
        expect(parent.children, isNotEmpty);
        for (final child in parent.children) {
          expect(child.blocks, isNotEmpty);
        }
      }
    },
  );

  testWidgets('All lists each parent with its categories in tree order', (
    tester,
  ) async {
    _tall(tester);
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();

    expect(find.text('$_tier · Flutter · 3 blocks'), findsOneWidget);
    final order = [
      'CONTROLS',
      'Buttons',
      'Orbit Button',
      'Pulse Button',
      'FEEDBACK',
      'Progress & loaders',
      'Ring Loader',
    ].map((text) => _y(tester, text)).toList();
    for (var i = 1; i < order.length; i++) {
      expect(order[i - 1] < order[i], isTrue, reason: 'item $i');
    }
    expect(find.text('A button with a moon.'), findsOneWidget);
    // A chip per parent with blocks, and none for empty parents.
    expect(find.text('Controls'), findsOneWidget);
    expect(find.text('Feedback'), findsOneWidget);
    expect(find.text('Content'), findsNothing);
  });

  testWidgets('a parent chip shows only its categories', (tester) async {
    _tall(tester);
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();

    await tester.tap(find.text('Feedback'));
    await tester.pumpAndSettle();
    expect(find.text('Ring Loader'), findsOneWidget);
    expect(find.text('Orbit Button'), findsNothing);
    expect(find.text('CONTROLS'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Orbit Button'), findsOneWidget);
    expect(find.text('Ring Loader'), findsOneWidget);
  });

  testWidgets('search lists the matching blocks as one flat list', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();

    await tester.enterText(find.byType(EditableText), 'ring');
    await tester.pump();
    expect(find.text('Ring Loader'), findsOneWidget);
    expect(find.text('1 RESULT'), findsOneWidget);
    expect(find.text('Orbit Button'), findsNothing);
    expect(find.text('All'), findsNothing);

    await tester.enterText(find.byType(EditableText), 'moon');
    await tester.pump();
    expect(find.text('Orbit Button'), findsOneWidget);
    expect(find.text('Pulse Button'), findsNothing);

    await tester.enterText(find.byType(EditableText), 'nothing like this');
    await tester.pump();
    expect(find.text('No matching blocks'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Clear search'));
    await tester.pump();
    expect(find.text('Orbit Button'), findsOneWidget);
    expect(find.text('Ring Loader'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a long category shows four rows and opens in full', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_manyButtons));
    await tester.pump();

    expect(find.text('Button 4'), findsOneWidget);
    expect(find.text('Button 5'), findsNothing);
    await tester.tap(find.text('See all 6'));
    await tester.pumpAndSettle();
    expect(find.text('CONTROLS'), findsOneWidget);
    for (var i = 1; i <= 6; i++) {
      expect(find.text('Button $i'), findsOneWidget);
    }

    await tester.tap(find.text('Button 6'));
    await tester.pumpAndSettle();
    expect(find.text('demo: 6'), findsOneWidget);
  });

  testWidgets('tapping a row pushes the demo, and back returns', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();

    await tester.tap(find.text('Pulse Button'));
    await tester.pumpAndSettle();
    expect(find.text('demo: pulse'), findsOneWidget);
    expect(find.text('Pulse Button'), findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('demo: pulse'), findsNothing);
    expect(find.text('Pulse Button'), findsOneWidget);
  });

  testWidgets('on iOS a swipe from the left edge goes back', (tester) async {
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();
    await tester.tap(find.text('Ring Loader'));
    await tester.pumpAndSettle();
    expect(find.text('demo: ring'), findsOneWidget);

    await tester.dragFrom(const Offset(4, 300), const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.text('demo: ring'), findsNothing);
    expect(find.text('Ring Loader'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('a swipe from the right edge opens the block menu', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();
    await tester.tap(find.text('Orbit Button'));
    await tester.pumpAndSettle();
    expect(find.text('Pulse Button'), findsNothing);

    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    await tester.dragFrom(Offset(width - 6, 300), const Offset(-240, 0));
    await tester.pumpAndSettle();
    expect(find.text('Controls'), findsOneWidget);
    expect(find.text('Buttons'), findsOneWidget);
    expect(find.text('Orbit Button'), findsOneWidget);

    // Another block takes this one's place: back goes to the gallery, not to the first block.
    await tester.tap(find.text('Pulse Button'));
    await tester.pumpAndSettle();
    expect(find.text('demo: pulse'), findsOneWidget);
    expect(find.text('demo: orbit'), findsNothing);
    expect(find.text('Orbit Button'), findsNothing);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(find.text('demo: pulse'), findsNothing);
    expect(find.text('Native Cook'), findsOneWidget);
  });

  testWidgets('the handle opens the menu and the scrim closes it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(_blocks));
    await tester.pump();
    await tester.tap(find.text('Ring Loader'));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Open block menu'));
    await tester.pumpAndSettle();
    expect(find.text('Progress & loaders'), findsOneWidget);
    expect(find.text('Ring Loader'), findsOneWidget);

    await tester.tapAt(const Offset(20, 300));
    await tester.pumpAndSettle();
    expect(find.text('Progress & loaders'), findsNothing);
    expect(find.text('demo: ring'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('with no blocks it says how to add one', (tester) async {
    await tester.pumpWidget(_app(const []));
    await tester.pump();
    expect(find.text('No blocks yet'), findsOneWidget);
    expect(find.text('npm run new -- <category> <slug>'), findsOneWidget);
  });
}
