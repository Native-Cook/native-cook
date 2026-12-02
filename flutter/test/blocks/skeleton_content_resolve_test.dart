import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/progress/skeleton_content_resolve/demo.dart';
import 'package:native_cook_free_flutter/blocks/progress/skeleton_content_resolve/motion.dart';
import 'package:native_cook_free_flutter/blocks/progress/skeleton_content_resolve/skeleton_content_resolve.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<SkeletonContentResolveState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester);
  await tester.pumpWidget(
    portView(const SkeletonContentResolveDemo(), reduced: reduced),
  );
  await tester.pump();
  return tester.state<SkeletonContentResolveState>(
    find.byType(SkeletonContentResolve),
  );
}

void main() {
  test('the film starts and ends on the settled first feed', () {
    final a = ScrFrame()..film(0);
    final b = ScrFrame()..film(ScrMotion.loop - 1e-9);
    expect(a.data, 0);
    expect(b.data, 0);
    expect(b.offset, closeTo(0, 1e-6));
    expect(b.sinceShow, ScrMotion.settled);
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SkeletonContentResolve(previewTime: t),
      loop: SkeletonContentResolve.loop,
      between: [1.2, 2.5, 3.6, 7, 8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo pulls and starts loading within two seconds',
    (tester) async {
      final state = await _open(tester);
      final first = await framePixels(tester);
      await _frames(tester, 1.4);
      expect(state.frame.offset, greaterThan(40));
      await _frames(tester, .6);
      expect(state.frame.sinceHide, greaterThanOrEqualTo(0));
      expect(state.frame.sinceShow, lessThan(0));
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a pull past the threshold loads the other feed, then the film comes back',
    (tester) async {
      final state = await _open(tester);
      final gesture = await tester.startGesture(const Offset(196, 420));
      for (var i = 0; i < 12; i++) {
        await gesture.moveBy(const Offset(0, 18));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.frame.reveal, 1);
      await gesture.up();
      await tester.pump();
      await _frames(tester, .1);
      expect(state.frame.sinceShow, lessThan(0));
      expect(state.clock.auto, isFalse);
      await _frames(tester, 2.6);
      expect(state.frame.data, 1);
      expect(state.frame.sinceShow, greaterThan(0));
      // Idle for 2 s after settling: it reloads the first feed and the film restarts.
      await _frames(tester, 5);
      expect(state.clock.auto, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the settled screen', (tester) async {
    await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
