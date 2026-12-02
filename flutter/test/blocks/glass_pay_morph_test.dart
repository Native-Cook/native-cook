import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_pay_morph/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_pay_morph/driver.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_pay_morph/glass_pay_morph.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_pay_morph/motion.dart';

import '../support/port_support.dart';

const _loop = GlassPayMorphMotion.loop;

dynamic _state(WidgetTester tester) => tester.state(find.byType(GlassPayMorph));
GlassPayMorphDriver _driver(WidgetTester tester) =>
    _state(tester).driver as GlassPayMorphDriver;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GlassPayMorphResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GlassPayMorph(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassPayMorph(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo condenses the card into the pill', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPayMorphResources.load);
    await tester.pumpWidget(portView(const GlassPayMorphDemo()));
    await tester.pump();
    final d = _driver(tester);
    expect(d.scene.w, 282);
    await _frames(tester, 100); // 1.67 s: docked, the pulse has started
    expect(d.scene.w, closeTo(192, 1));
    expect(d.scene.dock, closeTo(1, .001));
    expect(d.scene.pulse, greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the card pays, then the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPayMorphResources.load);
    await tester.pumpWidget(portView(const GlassPayMorph(autoPlay: true)));
    await tester.pump();
    final d = _driver(tester);
    final s = 393 / 402, dy = (852 - 874 * s) / 2;
    final card = Offset(207 * s, dy + 416 * s);
    final g = await tester.startGesture(card);
    await _frames(tester, 6);
    expect(d.mode, 1);
    expect(d.scene.scale, lessThan(.99)); // pressed in
    await g.up();
    await _frames(tester, 70);
    expect(
      d.tau,
      greaterThan(GlassPayMorphMotion.collapse1),
    ); // condensed and paid
    // Two seconds after the finger it turns back and the loop starts again.
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(d.mode, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the card and a tap cross-fades to paid', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPayMorphResources.load);
    await tester.pumpWidget(portView(const GlassPayMorphDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(200, 420));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(_state(tester).paid as double, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
