import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/rgb_glitch_headline/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/rgb_glitch_headline/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/rgb_glitch_headline/rgb_glitch_headline.dart';

import '../support/port_support.dart';

RgbGlitchHeadlineState _state(WidgetTester tester) =>
    tester.state<RgbGlitchHeadlineState>(find.byType(RgbGlitchHeadline));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the hash and a stepped frame are the same every time', () {
    expect(RgbGlitchHeadlineFrame.random(0), 0);
    final v = [for (var i = 0; i < 1000; i++) RgbGlitchHeadlineFrame.random(i)];
    expect(v.every((x) => x >= 0 && x < 1), isTrue);
    expect(v.reduce((a, b) => a + b) / 1000, closeTo(.5, .05));
    final block = RgbGlitchHeadlineBlock(
      size: 72,
      top: 280,
      bottom: 480,
      capHeight: 50,
      centreX: 196,
      centreY: 380,
    );
    final a = RgbGlitchHeadlineFrame()..make(37, 3, 1, block);
    final b = RgbGlitchHeadlineFrame()..make(37, 3, 1, block);
    expect(a.bandCount, inInclusiveRange(2, 5));
    expect(a.bandCount, b.bandCount);
    expect(a.split, b.split);
    a.strips(255, 505);
    expect(a.stripY0[0], 255);
    expect(a.stripY1[a.stripCount - 1], 505);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RgbGlitchHeadline(previewTime: t),
      loop: RgbGlitchHeadline.loop,
      between: [.6, 1.0, 2.1, 3.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo glitches in its first burst', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RgbGlitchHeadlineDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.glitch(), isNull);
    await _frames(tester, 1);
    expect(state.glitch(), isNotNull);
    await _frames(tester, 1);
    expect(tester.takeException(), isNull);
    expect(state.glitch(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap fires a burst; a drag tears a band', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const RgbGlitchHeadline(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    expect(state.glitch(), isNull);
    await tester.tapAt(const Offset(196, 600));
    await tester.pump();
    await _frames(tester, .1);
    expect(state.glitch(), isNotNull);
    await _frames(tester, .4);
    expect(state.glitch(), isNull);

    final y = state.block!.centreY;
    final gesture = await tester.startGesture(Offset(100, y));
    for (var i = 1; i <= 6; i++) {
      await gesture.moveTo(Offset(100 + 10.0 * i, y));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final torn = state.glitch()!;
    expect(torn.bandDx[torn.bandCount - 1], closeTo(54, 1e-6));
    await gesture.up();
    await tester.pump();
    await _frames(tester, .1);
    expect(state.glitch(), isNotNull); // the snap back
    await _frames(tester, 2.5);
    expect(state.glitch(), isNull);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the clean headline', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const RgbGlitchHeadlineDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).glitch(), isNull);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
