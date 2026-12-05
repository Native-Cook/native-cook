import 'package:flutter/widgets.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/rpg_inventory/resources.dart';
import 'package:native_cook_free_flutter/blocks/playground/rpg_inventory/rpg_inventory.dart';

import '../support/port_support.dart';

SemanticsNode node(WidgetTester tester, Pattern label) {
  final root = tester
      .binding
      .renderViews
      .single
      .owner!
      .semanticsOwner!
      .rootSemanticsNode!;
  SemanticsNode? found;
  void visit(SemanticsNode current) {
    if (label is String
        ? current.label == label
        : (label as RegExp).hasMatch(current.label))
      found ??= current;
    current.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  expect(found, isNotNull, reason: 'semantic target $label');
  return found!;
}

void activate(WidgetTester tester, String label) {
  final owner = tester.binding.renderViews.single.owner!.semanticsOwner!;
  owner.performAction(node(tester, label).id, SemanticsAction.tap);
}

Future<void> warm(
  WidgetTester tester,
  Widget child, {
  bool reduced = false,
}) async {
  await tester.pumpWidget(portView(child, reduced: reduced));
  await tester.runAsync(() async {
    await RpgInventory.loadResources();
  });
  await tester.pump();
}

Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

void main() {
  testWidgets('original images and all eight live shader programs load', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RpgInventory.loadResources);
    final resources = await tester.runAsync(RpgResources.load);
    expect(resources!.images.length, 36);
    expect(
      resources.programs.keys,
      containsAll([
        'liquid',
        'glass',
        'haze',
        'sheen',
        'seal',
        'meter',
        'bottle_aura',
        'magic_gradient',
      ]),
    );
  });

  testWidgets(
    'the rendered sixteen-second story closes at its original frame',
    (tester) async {
      await preparePort(tester, loadResources: RpgInventory.loadResources);
      await warm(tester, const RpgInventory(previewTime: 0));
      await tester.pump();
      await expectLoopCloses(
        tester,
        widgetAt: (t) => RpgInventory(previewTime: t),
        loop: RpgInventory.loop,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'manual choices, carousel, save, sort and cancel preserve the equipped potion',
    (tester) async {
      await withSemantics(tester, () async {
        await preparePort(tester, loadResources: RpgInventory.loadResources);
        await warm(tester, const RpgInventory());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        Future<void> tap(String label, [int milliseconds = 100]) async {
          activate(tester, label);
          await tester.pump();
          await tester.pump(Duration(milliseconds: milliseconds));
          expect(tester.takeException(), isNull, reason: label);
        }

        await tap('Break the seal using a spell');
        expect(node(tester, 'Experience 90 percent'), isNotNull);
        await tap('Choose equipped potion', 900);
        await tap('UnEquip Item');
        await tap('Save Changes', 900);
        await tap('Choose equipped potion', 900);
        expect(node(tester, 'Equip Item'), isNotNull);

        Future<void> swipeToNext() async {
          await tester.dragFrom(
            node(tester, RegExp(r'^(Life Potion|Mana Elixir)\. ')).rect.center,
            const Offset(-220, 0),
          );
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 700));
        }

        await swipeToNext();
        await swipeToNext();
        expect(node(tester, RegExp(r'^Elixir of Clarity\. ')), isNotNull);
        await tap('Equip Item');
        await tap('Save Changes', 900);
        await tap('Open inventory', 700);
        expect(node(tester, 'Heartbloom Tonic, 3 owned'), isNotNull);
        await tap('Sort potions by quantity', 700);
        expect(node(tester, 'Restore original order'), isNotNull);
        final clarity = node(tester, 'Elixir of Clarity, 4 owned').rect.center;
        final life = node(tester, 'Life Potion, 3 owned').rect.center;
        expect(clarity.dy, lessThan(life.dy));
        await tap('Heartbloom Tonic, 3 owned', 900);
        await tap('Equip Item');
        await tap('Cancel', 900);
        await tap('Back to chapter', 700);
        await tap('Choose equipped potion', 900);
        expect(node(tester, RegExp(r'^Elixir of Clarity\. ')), isNotNull);
        expect(node(tester, 'UnEquip Item'), isNotNull);
        await tester.pumpWidget(portView(const RpgInventory(), reduced: true));
        await tester.pump();
        expect(node(tester, RegExp(r'^Elixir of Clarity\. ')), isNotNull);
        expect(node(tester, 'UnEquip Item'), isNotNull);
        await tester.pumpWidget(const SizedBox());
      });
    },
  );

  testWidgets(
    'reduced motion stays still while manual controls remain available',
    (tester) async {
      await withSemantics(tester, () async {
        await preparePort(tester, loadResources: RpgInventory.loadResources);
        await tester.pumpWidget(
          portView(const RpgInventory(autoPlay: true), reduced: true),
        );
        await tester.pump();
        final first = await framePixels(tester);
        await tester.pump(const Duration(seconds: 13));
        expect(await framePixels(tester), equals(first));
        expect(node(tester, 'Experience 62 percent'), isNotNull);
        activate(tester, 'Choose equipped potion');
        await tester.pump();
        expect(node(tester, 'Cancel'), isNotNull);
        activate(tester, 'Cancel');
        await tester.pump();
        expect(node(tester, 'Choose equipped potion'), isNotNull);
        await tester.pumpWidget(const SizedBox());
      });
    },
  );
}
