import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/walk_radius_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/walk_radius_dial/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/walk_radius_dial/walk_radius_dial.dart';

import '../support/port_support.dart';

typedef _K = WalkRadiusDialMetrics;
typedef _Model = WalkRadiusDialModel;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(WalkRadiusDial)) as dynamic).model as _Model;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo's dial on the port screen: 340 x 476, centred on a 540 pt stage under the 62 pt inset.
const _origin = Offset(
  (393 - _K.width) / 2,
  62 + (852 - 62 - 34 - _K.height) / 2,
);
const _center = Offset(_K.width / 2, _K.dialY);

void main() {
  test('the film pulls out to 18, pushes in to 4 and comes back to 6', () {
    expect(_Model.filmAt(0).minutes, 6);
    expect(_Model.filmAt(1.5).press.value(1.5), 1);
    expect(_Model.filmAt(2.6).minutes, 18);
    expect(_Model.filmAt(4.9).minutes, 4);
    final end = _Model.filmAt(7.99);
    expect(end.minutes, 6);
    expect(end.radius.value(end.clock), closeTo(end.radiusFor(6), 1e-3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: WalkRadiusDial(previewTime: t)),
      loop: WalkRadiusDial.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag on the handle and a tap on the map set the minutes, then it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const WalkRadiusDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the handle is held and pulled out
      expect(m.press.value(m.clock), greaterThan(.9));
      expect(m.radius.value(m.clock), greaterThan(m.radiusFor(12)));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 1.5);
      expect(m.minutes, 18);

      // Drag the handle 40 pt inward: the circle follows and settles on a minute.
      final edge = _origin + _center + Offset(m.radius.value(m.clock), 0);
      final g = await tester.startGesture(edge);
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(-5, 0),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(m.begin, isNull);
      expect(m.press.value(m.clock), greaterThan(.5));
      await tester.pump(const Duration(milliseconds: 200));
      await g.up(timeStamp: const Duration(milliseconds: 500));
      await _play(tester, 1);
      final dragged = m.minutes;
      expect(dragged, m.snapped(_K.maxRadius - 40));
      expect(m.radius.value(m.clock), closeTo(m.radiusFor(dragged), .5));

      // A tap on the map 90 pt from the centre moves the edge there.
      await tester.tapAt(_origin + _center + const Offset(0, 90));
      await _play(tester, 1);
      expect(m.minutes, m.snapped(90));

      // Quiet for 2 s: back to 6 minutes, and the loop starts again.
      await _play(tester, 2);
      expect(m.minutes, 6);
      expect(m.begin, isNotNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap on the map jumps and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const WalkRadiusDialDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_origin + _center + const Offset(-120, 0));
      await tester.pump();
      expect(m.minutes, m.snapped(120));
      expect(m.radius.value(m.clock), m.radiusFor(m.minutes));
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
