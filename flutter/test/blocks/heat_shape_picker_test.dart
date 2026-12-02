import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/heat_shape_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/heat_shape_picker/heat_shape_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/heat_shape_picker/motion.dart';

import '../support/port_support.dart';

HeatShapePickerState _state(WidgetTester tester) =>
    tester.state(find.byType(HeatShapePicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

const _l = HeatShapePickerLayout(393, 852, 62, 34);

void main() {
  test('the loop walks Boost, Warm, Eco, Breeze and ends on Boost again', () {
    final f = HeatShapePickerFrame();
    for (final (t, sel, ring) in const [
      (0.0, 0, 0.0),
      (2.0, 1, 1.0),
      (4.5, 2, 2.0),
      (6.5, 3, 3.0),
      (7.99, 0, 0.0),
    ]) {
      f.automatic(t, reduced: false);
      expect(f.selected, sel, reason: 't = $t');
      expect(f.ring, closeTo(ring, .02), reason: 't = $t');
    }
    f.automatic(5.5, reduced: false);
    expect(f.morph, greaterThan(0));
    f.automatic(7.999, reduced: false);
    final end = HeatShapePickerModel.radius(.3, f.pose, f.time);
    f.automatic(0, reduced: false);
    expect(end, closeTo(HeatShapePickerModel.radius(.3, f.pose, f.time), .5));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => HeatShapePicker(previewTime: t),
      loop: HeatShapePicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a chip tap picks Eco; a fling on the body moves on; the loop resumes',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const HeatShapePickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2.1); // the first beat: Boost has morphed into Warm
      expect(_state(tester).selected, 1);
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(Offset(_l.x(28 + 87.0 * 2) + 38, _l.y(676) + 38));
      await _play(tester, 1);
      expect(_state(tester).selected, 2);

      final g = await tester.startGesture(Offset(_l.cx, _l.cy));
      await _play(tester, .2);
      expect(_state(tester).grip.value(_state(tester).now), greaterThan(.5));
      for (var i = 0; i < 6; i++) {
        await g.moveBy(const Offset(-12, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _play(tester, 1);
      expect(_state(tester).selected, 3);
      await _play(
        tester,
        1.5,
      ); // 2 s after release the loop carries on from Breeze
      expect(_state(tester).selected, 3);
      await _play(tester, 1.3); // and picks Boost 1.55 s later
      expect(_state(tester).selected, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: shapes crossfade without wobble, the body does not pull',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const HeatShapePickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await _play(tester, .5);
      expect(await framePixels(tester), equals(rest));
      await _play(tester, 1.6);
      expect(_state(tester).selected, 1);
      expect(_state(tester).frame.morph, 0);
      final g = await tester.startGesture(Offset(_l.cx, _l.cy));
      await _play(tester, .3);
      expect(_state(tester).grip.value(_state(tester).now), 0);
      await g.up();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
