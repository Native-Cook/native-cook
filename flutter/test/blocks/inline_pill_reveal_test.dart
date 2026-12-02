import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/inline_pill_reveal/art.dart';
import 'package:native_cook_free_flutter/blocks/text/inline_pill_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/inline_pill_reveal/inline_pill_reveal.dart';
import 'package:native_cook_free_flutter/blocks/text/inline_pill_reveal/motion.dart';

import '../support/port_support.dart';

const _loop = InlinePillRevealMotion.loop;

InlinePillRevealState _state(WidgetTester tester) =>
    tester.state(find.byType(InlinePillReveal));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: InlinePillRevealResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => InlinePillReveal(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens the pill', (tester) async {
    await preparePort(tester, loadResources: InlinePillRevealResources.load);
    await tester.pumpWidget(portView(const InlinePillRevealDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester);
    expect(s.driver.clock, closeTo(2, .02));
    expect(s.frame.open, greaterThan(.5));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap on the line opens the scene, and 2 s later it closes and loops',
    (tester) async {
      await preparePort(tester, loadResources: InlinePillRevealResources.load);
      await tester.pumpWidget(portView(const InlinePillRevealDemo()));
      await tester.pump();
      await _frames(tester, 15);
      final s = _state(tester);
      await tester.tapAt(const Offset(196.5, 426));
      await tester.pump();
      expect(s.driver.manual, isTrue);
      await _frames(tester, 100);
      expect(s.frame.full, closeTo(1, 1e-6));
      expect(s.frame.ctaIn, closeTo(1, 1e-6));
      // 2 s after the tap it eases closed over 1.5 s, then the film starts again.
      await _frames(tester, 140);
      expect(s.driver.manual, isFalse);
      expect(s.driver.clock, lessThan(.6));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a sideways drag scrubs the reveal', (tester) async {
    await preparePort(tester, loadResources: InlinePillRevealResources.load);
    await tester.pumpWidget(portView(const InlinePillRevealDemo()));
    await tester.pump();
    final s = _state(tester);
    final gesture = await tester.startGesture(const Offset(100, 430));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(120, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.driver.dragging, isTrue);
    expect(s.frame.open, greaterThan(.3));
    expect(s.frame.full, 0);
    await gesture.up();
    await _frames(tester, 30);
    expect(s.driver.manual, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'Reduce Motion holds the revealed scene; a tap fades to the line',
    (tester) async {
      await preparePort(tester, loadResources: InlinePillRevealResources.load);
      await tester.pumpWidget(
        portView(const InlinePillRevealDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(_state(tester).frame.full, 1);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(const Offset(196.5, 426));
      await tester.pump();
      await _frames(tester, 20);
      expect(tester.hasRunningAnimations, isFalse);
      expect(_state(tester).shown, 0);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
