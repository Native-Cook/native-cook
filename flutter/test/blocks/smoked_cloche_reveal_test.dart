import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/smoked_cloche_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/smoked_cloche_reveal/smoked_cloche_reveal.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<SmokedClocheRevealState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester, loadResources: ScrvResources.load);
  await tester.pumpWidget(
    portView(const SmokedClocheRevealDemo(), reduced: reduced),
  );
  await tester.pump();
  return tester.state<SmokedClocheRevealState>(find.byType(SmokedClocheReveal));
}

void main() {
  testWidgets('the shader loads', (tester) async {
    await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(
        'lib/blocks/details/smoked_cloche_reveal/cloche.frag',
      ),
    );
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester, loadResources: ScrvResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SmokedClocheReveal(previewTime: t),
      loop: SmokedClocheReveal.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts lifting the cloche', (tester) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(state.clock.result.lift, greaterThan(.5));
    expect(state.clock.result.mode, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drawing the cloche up uncovers the dish, a tap covers it', (
    tester,
  ) async {
    final state = await _open(tester);
    final gesture = await tester.startGesture(const Offset(196, 330));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(
        const Offset(0, -20),
        timeStamp: Duration(milliseconds: 20 * (i + 1)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.clock.manual, isTrue);
    expect(state.clock.result.lift, greaterThan(.35));
    await gesture.up(timeStamp: const Duration(milliseconds: 220));
    await _frames(tester, .6);
    expect(state.clock.result.lift, closeTo(1, 1e-6));
    await tester.tapAt(const Offset(196, 330));
    await _frames(tester, 1);
    expect(state.clock.result.lift, closeTo(0, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Add to Cart throws the bowl and counts it', (tester) async {
    final state = await _open(tester);
    await tester.tapAt(const Offset(330, 790));
    await _frames(tester, 1.4);
    expect(state.clock.count, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the covered dish', (tester) async {
    await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
