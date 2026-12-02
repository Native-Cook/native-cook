import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/shred_blur_number/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/shred_blur_number/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/shred_blur_number/shred_blur_number.dart';

import '../support/port_support.dart';

typedef _M = ShredBlurNumberMotion;

ShredBlurNumberState _state(WidgetTester tester) =>
    tester.state(find.byType(ShredBlurNumber));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('shaders load', (tester) async {
    await tester.runAsync(ShredBlurNumberResources.load);
    expect(ShredBlurNumberResources.ready, isTrue);
    expect(ShredBlurNumberResources.inkAt100('19')!.width, greaterThan(50));
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ShredBlurNumberResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ShredBlurNumber(autoPlay: true, previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo shreds the number', (tester) async {
    await preparePort(tester, loadResources: ShredBlurNumberResources.load);
    await tester.pumpWidget(portView(const ShredBlurNumberDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final before = await framePixels(tester);
    await _frames(tester, 90);
    final state = _state(tester);
    expect(state.elapsed, closeTo(2, .05));
    expect(state.shown.$1, greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(before)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag shreds and blurs, and 2.8 s after release the loop restarts',
    (tester) async {
      await preparePort(tester, loadResources: ShredBlurNumberResources.load);
      await tester.pumpWidget(portView(const ShredBlurNumberDemo()));
      await tester.pump();
      await _frames(tester, 10);
      final state = _state(tester);
      final gesture = await tester.startGesture(const Offset(196, 400));
      await tester.pump();
      await gesture.moveBy(const Offset(120, 250));
      await _frames(tester, 20);
      expect(state.manual, isTrue);
      expect(state.shown.$1, closeTo(1, .01));
      expect(state.shown.$3, closeTo(1, .01));
      await gesture.up();
      await _frames(tester, 150);
      expect(state.manual, isTrue);
      await _frames(tester, 40);
      expect(state.manual, isFalse);
      expect(state.elapsed, lessThan(.5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the clean poster', (tester) async {
    await preparePort(tester, loadResources: ShredBlurNumberResources.load);
    await tester.pumpWidget(
      portView(const ShredBlurNumberDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).shown, (0.0, 0.0, 0.0));
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
