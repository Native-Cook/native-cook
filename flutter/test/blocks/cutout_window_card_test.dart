import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/cutout_window_card/artwork.dart';
import 'package:native_cook_free_flutter/blocks/cards/cutout_window_card/cutout_window_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/cutout_window_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/cutout_window_card/motion.dart';

import '../support/port_support.dart';

typedef _M = CutoutWindowCardMotion;

// The panel's centre on the test phone (393 x 852, insets 62 / 34).
const _centre = Offset(196.5, 62 + (852 - 62 - 34) / 2);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the loop flicks a page every three seconds and closes', () {
    expect(_M.loopFrame(0), (0, 0, 0, 0));
    expect(_M.loopFrame(.79).$1, 0);
    final mid = _M.loopFrame(1.0);
    expect(mid.$1, inExclusiveRange(0, 1));
    expect(mid.$3, lessThan(-1)); // the card leans against the slide
    expect(_M.loopFrame(3.7).$1, 1);
    expect(_M.loopFrame(3.7).$3, 0);
    expect(_M.loopFrame(8.99).$1, 3);
    expect(_M.loopFrame(8.99).$3, 0);
    expect(_M.relative(0, 3, 3), _M.relative(0, 0, 3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CutoutWindowCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CutoutWindowCard(previewTime: t),
      loop: CutoutWindowCard.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns its first page within two seconds', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await preparePort(tester, loadResources: CutoutWindowCardResources.load);
    await tester.pumpWidget(portView(const CutoutWindowCardDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(find.bySemanticsLabel('Winter Breaks'), findsOneWidget);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Villa Escapes'), findsOneWidget);
    expect(await framePixels(tester), isNot(equals(first)));
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe turns one page; 2.5 s later the loop resumes from it', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await preparePort(tester, loadResources: CutoutWindowCardResources.load);
    await pumpAt(tester, (t) => CutoutWindowCard(previewTime: t), 3);
    final villa = await framePixels(tester);
    await tester.pumpWidget(const SizedBox());
    var changed = -1;
    await tester.pumpWidget(
      portView(CutoutWindowCard(onChange: (i) => changed = i)),
    );
    await tester.pump();
    await _frames(tester, .3);
    final gesture = await tester.startGesture(_centre);
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _frames(
      tester,
      .3,
    ); // a long drag: the loop's flick at 0.8 s does not happen
    await gesture.up();
    await tester.pump();
    await _frames(tester, 1);
    expect(changed, 1);
    expect(find.bySemanticsLabel('Villa Escapes'), findsOneWidget);
    await _frames(tester, 1.4);
    expect(await framePixels(tester), equals(villa));
    await _frames(
      tester,
      1.6,
    ); // the loop is back and flicks again 0.8 s after restarting
    expect(find.bySemanticsLabel('Summer Hot Spots'), findsOneWidget);
    expect(changed, 2);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first page and cross-fades a swipe', (
    tester,
  ) async {
    await preparePort(tester, loadResources: CutoutWindowCardResources.load);
    await tester.pumpWidget(
      portView(const CutoutWindowCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final gesture = await tester.startGesture(_centre);
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump();
    expect(await framePixels(tester), isNot(equals(rest)));
    await gesture.up();
    await _frames(tester, 4);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
