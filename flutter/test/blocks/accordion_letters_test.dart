import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/accordion_letters/accordion_letters.dart';
import 'package:native_cook_free_flutter/blocks/text/accordion_letters/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/accordion_letters/motion.dart';

import '../support/port_support.dart';

const _loop = AccordionMotion.loop;

AccordionLettersState _state(WidgetTester tester) =>
    tester.state(find.byType(AccordionLetters));

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => AccordionLetters(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo flips the rows and cuts to B', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const AccordionLettersDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final state = _state(tester);
    expect(state.beatAt(state.now).$1, 0);
    await _frames(tester, 60);
    expect(state.beatAt(state.now).$1, 0);
    expect(await framePixels(tester), isNot(equals(first))); // rows flipped
    await _frames(tester, 60);
    final (beat, tau) = state.beatAt(state.now);
    expect(beat, 1);
    expect(tau, closeTo(.8, .02));
    expect(find.bySemanticsLabel('BBBBB'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap plays the next beat, a drag pulls the bulge', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const AccordionLettersDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    expect(state.beatAt(state.now).$1, 1);
    expect(state.beatAt(state.now).$2, closeTo(0, .02));
    await _frames(tester, 90);
    expect(state.beatAt(state.now), (1, AccordionMotion.beat)); // holds its end

    final gesture = await tester.startGesture(const Offset(40, 400));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(20, 0));
      await tester.pump(const Duration(microseconds: 16667));
    }
    await _frames(tester, 20);
    expect(state.blend, closeTo(1, .01));
    expect(state.trailAt(0), greaterThan(.5));
    await gesture.up();
    await _frames(tester, 60);
    expect(state.blend, 1); // the shape stays until the idle return
    await _frames(tester, 75); // 2 s after the release
    expect(state.blend, lessThan(1));
    expect(state.beatAt(state.now).$1, 0); // the loop starts over
    await _frames(tester, 40);
    expect(state.blend, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds equal widths; a tap cuts to B', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const AccordionLettersDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = _state(tester);
    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    expect(state.beatAt(state.now).$1, 1);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2100));
    await tester.pump();
    expect(state.beatAt(state.now).$1, 0);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
