import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/gooey_radial_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/gooey_radial_picker/gooey_radial_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/gooey_radial_picker/motion.dart';

import '../support/port_support.dart';

GooeyRadialPickerState _state(WidgetTester tester) =>
    tester.state(find.byType(GooeyRadialPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The picker's centre in the demo: the middle of the safe area.
const _c = Offset(196.5, 62 + (852 - 62 - 34) / 2);

void main() {
  test(
    'the script turns half a turn back, steps twice and comes home to Calm',
    () {
      final sim = GooeyRadialPickerSim(8, 2);
      for (final (t, hot) in const [
        (0.9, 2),
        (2.2, 6),
        (3.6, 5),
        (5.0, 4),
        (7.9, 2),
      ]) {
        GooeyRadialPickerFilm.replay(sim, t);
        expect(sim.hot, hot, reason: 't = $t');
      }
      expect(sim.resting, isTrue);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GooeyRadialPicker(previewTime: t),
      loop: GooeyRadialPicker.loop,
      between: const [1.5, 3, 6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a tap on the top option takes it, 2.8 s later the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const GooeyRadialPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: half a turn back to Sad
      expect(_state(tester).sim.hot, 6);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(_state(tester).sim.hot, 2);
      expect(await framePixels(tester), equals(first)); // one loop later

      final g = await tester.startGesture(_c + const Offset(0, -123));
      await tester.pump();
      expect(_state(tester).playing, isFalse);
      await _play(tester, .3);
      await g.up();
      await _play(tester, .5);
      expect(_state(tester).sim.hot, 0);
      await _play(tester, 1.4);
      expect(_state(tester).sim.hot, 0);
      await _play(tester, 1);
      expect(_state(tester).playing, isTrue);
      expect(_state(tester).sim.hot, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no script; a drag jumps the selection and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const GooeyRadialPickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final g = await tester.startGesture(_c + const Offset(-123, 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      await g.up();
      await tester.pump();
      expect(_state(tester).sim.hot, 6);
      await tester.pump(const Duration(milliseconds: 50));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
