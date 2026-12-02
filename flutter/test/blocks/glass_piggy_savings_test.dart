import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_piggy_savings/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_piggy_savings/glass_piggy_savings.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_piggy_savings/motion.dart';

import '../support/port_support.dart';

const _loop = GlassPiggySavingsMotion.loop;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(GlassPiggySavings));
GlassPiggySavingsFrame _frame(WidgetTester tester) =>
    _state(tester).frame as GlassPiggySavingsFrame;
GlassPiggySavingsLayout _layout(WidgetTester tester) =>
    _state(tester).layout as GlassPiggySavingsLayout;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GlassPiggySavingsResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GlassPiggySavings(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassPiggySavings(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo tosses the first coin', (tester) async {
    await preparePort(tester, loadResources: GlassPiggySavingsResources.load);
    await tester.pumpWidget(portView(const GlassPiggySavingsDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.t, 0);
    await _frames(tester, 84); // 1.4 s: the coin is in the air over the pig
    expect(f.t, closeTo(1.4, .02));
    expect(f.dot(2), 0);
    await _frames(tester, 36); // 2 s: it lands in the slot and the pig squashes
    expect(f.pig.energy, greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging the \$5 coin into the pig adds it to the total', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPiggySavingsResources.load);
    await tester.pumpWidget(portView(const GlassPiggySavingsDemo()));
    await tester.pump();
    final f = _frame(tester), l = _layout(tester);
    final g = await tester.startGesture(Offset(l.chipX(1), l.chipY));
    await tester.pump();
    expect(f.held.on, isTrue);
    for (var i = 0; i < 10; i++) {
      await g.moveTo(
        Offset(
          l.chipX(1) + (l.slotX - l.chipX(1)) * (i + 1) / 10,
          l.chipY + (l.slotY + 10 - l.chipY) * (i + 1) / 10,
        ),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await g.up();
    await _frames(tester, 30);
    expect(f.bonus, 5);
    expect(f.plus, 5);
    expect(f.total, greaterThanOrEqualTo(1241));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: GlassPiggySavingsResources.load);
    await tester.pumpWidget(
      portView(const GlassPiggySavingsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_frame(tester).t, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
