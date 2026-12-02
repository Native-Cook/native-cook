import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/eyewear_lens_tint/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/eyewear_lens_tint/eyewear_lens_tint.dart';
import 'package:native_cook_free_flutter/blocks/details/eyewear_lens_tint/motion.dart';

import '../support/port_support.dart';

const _loop = EyewearLensTintMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

EyewearLensTintState _state(WidgetTester tester) =>
    tester.state(find.byType(EyewearLensTint));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: EyewearLensTintResources.load);
    for (final t in [
      0.0,
      _loop / 4,
      _loop / 2,
      _loop * 3 / 4,
      .9,
      2.0,
      9.4,
      _loop,
    ]) {
      await pumpAt(tester, (t) => EyewearLensTint(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => EyewearLensTint(previewTime: t),
      loop: _loop,
      between: [.9, 2.0, 9.4],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo carries Rose into the right lens', (
    tester,
  ) async {
    await preparePort(tester, loadResources: EyewearLensTintResources.load);
    await tester.pumpWidget(portView(const EyewearLensTintDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.frame.from, 0);
    await _frames(tester, 2);
    expect(state.frame.to, 1);
    expect(state.frame.lens, 1);
    expect(state.frame.pour, greaterThan(.3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging a drop onto a lens pours it; a sideways drag sweeps the glare',
    (tester) async {
      await preparePort(tester, loadResources: EyewearLensTintResources.load);
      await tester.pumpWidget(portView(const EyewearLensTint(autoPlay: false)));
      await tester.pump();
      final state = _state(tester);
      final l = state.layout;
      expect(tester.hasRunningAnimations, isFalse);
      final drop = Offset(l.dropX, l.dropY(2));
      final lens = Offset(l.lensAX, l.lensAY + 28);
      final gesture = await tester.startGesture(drop);
      for (var i = 1; i <= 20; i++) {
        await gesture.moveTo(Offset.lerp(drop, lens, i / 20)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.frame.carryOn, greaterThan(.9));
      await gesture.up();
      await _frames(tester, .5);
      expect(state.frame.to, 2);
      expect(state.frame.lens, 0);
      await _frames(tester, 1.2);
      expect(state.frame.from, 2);
      expect(tester.hasRunningAnimations, isFalse);

      final glare = await tester.startGesture(const Offset(150, 250));
      await glare.moveBy(const Offset(70, 0));
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.frame.glare, closeTo(.5, .01));
      await glare.up();
      await _frames(tester, 1.5);
      expect(state.frame.glare, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: EyewearLensTintResources.load);
    await tester.pumpWidget(
      portView(const EyewearLensTintDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => EyewearLensTint(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
