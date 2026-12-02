import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/rotating_word_headline/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/rotating_word_headline/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/rotating_word_headline/rotating_word_headline.dart';

import '../support/port_support.dart';

const _loop = RotatingWordHeadlineMotion.loop;

RotatingWordHeadlineState _state(WidgetTester tester) =>
    tester.state(find.byType(RotatingWordHeadline));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RotatingWordHeadline(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo rolls to the second word', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const RotatingWordHeadlineDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).position, 0);
    await _frames(tester, 120);
    expect(_state(tester).position, closeTo(1, 1e-9));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the word rolls to the next, and the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const RotatingWordHeadlineDemo()));
    await tester.pump();
    await _frames(tester, 30);
    await tester.tapAt(const Offset(60, 272));
    await tester.pump();
    await _frames(tester, 60);
    final state = _state(tester);
    expect(state.driver.lastTouch, isNotNull);
    expect(state.position, closeTo(1, .02));
    await _frames(
      tester,
      90,
    ); // 2 s idle, then the 0.9 s return to the first word
    await _frames(tester, 60);
    expect(state.position, closeTo(0, 1e-6));
    expect(state.driver.ghostOpacity, greaterThanOrEqualTo(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag up scrubs forward', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const RotatingWordHeadlineDemo()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(60, 272));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = _state(tester);
    expect(state.driver.dragging, isTrue);
    expect(state.position, greaterThan(1.5));
    await gesture.up();
    await _frames(tester, 60);
    expect(state.position, closeTo(2, .05));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(
      portView(const RotatingWordHeadlineDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).position, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
