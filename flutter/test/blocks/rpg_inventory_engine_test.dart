import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/rpg_inventory/engine.dart';
import 'package:native_cook_free_flutter/blocks/playground/rpg_inventory/model.dart';

void main() {
  test(
    'RPG story follows the native reference and closes at sixteen seconds',
    () {
      final checkpoints = <(double, bool, bool, int?, int)>[
        (0, false, false, 0, 2),
        (1.6, false, false, 0, 0),
        (2.8, false, true, 0, 0),
        (3.6, false, true, 0, 0),
        (5.4, false, true, 0, 0),
        (6.5, false, true, 2, 0),
        (7.5, true, false, 2, 0),
        (9.2, true, false, 2, 0),
        (10.6, true, true, 2, 0),
        (11.7, true, true, 2, 0),
        (12.9, true, true, 2, 0),
        (13.8, false, false, 2, 0),
        (14.8, false, false, 0, 2),
        (rpgInventoryLoop, false, false, 0, 2),
      ];
      for (final (time, inventory, modal, equipped, choice) in checkpoints) {
        final engine = RpgEngine.atTime(time);
        expect(engine.inventory, inventory, reason: 'inventory at $time');
        expect(engine.modal, modal, reason: 'modal at $time');
        expect(engine.equipped, equipped, reason: 'equipped at $time');
        expect(engine.choice, choice, reason: 'choice at $time');
        engine.dispose();
      }
      final sorted = RpgEngine.atTime(9.2);
      expect(sorted.order, [2, 1, 4, 0, 3]);
      sorted.dispose();
    },
  );

  test('skipped frames still restore the complete resting state', () {
    final engine = RpgEngine();
    for (final time in [0.0, 9.1, 14.8]) {
      engine.tick(time, true);
    }
    expect(engine.inventory, isFalse);
    expect(engine.modal, isFalse);
    expect(engine.equipped, 0);
    expect(engine.choice, 2);
    expect(engine.sorted, isFalse);
    engine.dispose();
  });

  test(
    'save commits Clarity and cancel preserves it while viewing Heartbloom',
    () {
      final engine = RpgEngine();
      engine.open(0);
      engine.tick(.8, false);
      engine.goTo(2);
      engine.toggle();
      engine.close(true);
      engine.tick(1.6, false);
      expect(engine.equipped, 2);
      expect(engine.modal, isFalse);
      engine.inventory = true;
      engine.sort();
      expect(engine.order, [2, 1, 4, 0, 3]);
      engine.open(4);
      engine.tick(2.4, false);
      engine.toggle();
      expect(engine.pending, 4);
      engine.close(false);
      engine.tick(3.3, false);
      expect(engine.equipped, 2);
      expect(engine.modal, isFalse);
      engine.dispose();
    },
  );

  test(
    'reduced motion removes flight, keeps controls and does not autoplay',
    () {
      final engine = RpgEngine()..reduced = true;
      engine.open(0);
      expect(engine.flight, isNull);
      expect(engine.targets.any((t) => t.label == 'UnEquip Item'), isTrue);
      engine.toggle();
      engine.close(true);
      expect(engine.equipped, isNull);
      expect(engine.modal, isFalse);
      engine.tick(9.2, true);
      expect(engine.inventory, isFalse);
      expect(engine.choice, 2);
      expect(engine.artTime(9.2), 0);
      engine.dispose();
    },
  );
}
