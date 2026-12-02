import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/lenticular_edition_pass/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/lenticular_edition_pass/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/lenticular_edition_pass/lenticular_edition_pass.dart';
import 'package:native_cook_free_flutter/blocks/cards/lenticular_edition_pass/motion.dart';

import '../support/port_support.dart';

const _loop = LenticularEditionPass.loop;

LenticularEditionPassState _state(WidgetTester tester) =>
    tester.state(find.byType(LenticularEditionPass));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: LenticularEditionPassResources.load,
    );
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LenticularEditionPass(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts turning the card', (tester) async {
    await preparePort(
      tester,
      loadResources: LenticularEditionPassResources.load,
    );
    await tester.pumpWidget(portView(const LenticularEditionPassDemo()));
    await tester.pump();
    expect(_state(tester).current.pose.yaw, -9);
    await _frames(tester, 2);
    // 2 s: past the anticipation, the card swings towards the second view.
    expect(_state(tester).current.pose.yaw, greaterThan(0));
    await _frames(tester, 1);
    expect(LepGeometry.meanViewB(_state(tester).current), greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag turns the card and it settles on a view', (tester) async {
    await preparePort(
      tester,
      loadResources: LenticularEditionPassResources.load,
    );
    await tester.pumpWidget(
      portView(const LenticularEditionPass(autoPlay: false)),
    );
    await tester.pump();
    final s = _state(tester);
    final g = await tester.startGesture(const Offset(196, 366));
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(18, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(s.current.pose.yaw, greaterThan(7.5));
    await g.up(timeStamp: const Duration(milliseconds: 176));
    await _frames(tester, 1);
    expect(s.current.pose.yaw, closeTo(12, .01));
    expect(LepGeometry.meanViewB(s.current), greaterThan(.5));
    await _frames(tester, 2);
    // Back to rest after the hold, then asleep (no autoplay).
    expect(s.current.pose.yaw, -9);
    expect(tester.hasRunningAnimations, isFalse);
    // A thumbnail chooses the second view.
    await tester.tapAt(const Offset(123, 669.5));
    await _frames(tester, .9);
    expect(s.current.pose.yaw, closeTo(12, .01));
    // Add to collection.
    await _frames(tester, 2);
    await tester.tapAt(const Offset(196, 782));
    await _frames(tester, .5);
    expect(s.current.collectionMix, closeTo(1, .001));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds a flat card', (tester) async {
    await preparePort(
      tester,
      loadResources: LenticularEditionPassResources.load,
    );
    await tester.pumpWidget(
      portView(const LenticularEditionPassDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).current.pose.yaw, 0);
    await tester.tapAt(const Offset(123, 669.5));
    await _frames(tester, .5);
    expect(LepGeometry.meanViewB(_state(tester).current), 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
