import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/four_elements_class_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/four_elements_class_picker/four_elements_class_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/four_elements_class_picker/motion.dart';

import '../support/port_support.dart';

typedef _S = FourElementsClassPickerState;

_S _state(WidgetTester tester) =>
    tester.state<_S>(find.byType(FourElementsClassPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => FourElementsClassPicker(previewTime: t);

/// A point of the 393 × 852 screen in the test's coordinates (the demo fills the view at scale 1).
Offset _at(WidgetTester tester, Offset p) =>
    tester.getTopLeft(find.byType(FourElementsClassPicker)) + p;

void main() {
  test('the film traces Breathe, Kindle, Flow, then Ground', () {
    final pose = FecPose();
    for (final (t, selected) in const [
      (.5, 0),
      (1.8, 1),
      (2.5, 2),
      (4.0, 3),
      (6.0, 0),
      (7.8, 0),
    ]) {
      pose.loop(t);
      expect(pose.selected, selected, reason: 't = $t');
    }
    pose.loop(4.5);
    expect(pose.cards[3].progress, 1);
    expect(pose.detailTo, 3);
    expect(FecMark.all[0].point(0), const Offset(50, 9));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: FourElementsClassPicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap traces a tile, the panel scrubs, 2.6 s later it loops again',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const FourElementsClassPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: Breathe is being traced
      expect(_state(tester).pose.selected, 1);
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(_at(tester, _S.tile(3).center));
      await _play(tester, .8);
      expect(_state(tester).manualLive, isTrue);
      expect(_state(tester).pose.selected, 3);
      expect(_state(tester).pose.cards[3].progress, closeTo(1, 1e-9));

      // Slide the panel to the right by two steps: Flow → Breathe.
      final g = await tester.startGesture(_at(tester, _S.detailBox.center));
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(15, 0));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up();
      await _play(tester, .8);
      expect(_state(tester).pose.selected, 1);

      await tester.tapAt(_at(tester, _S.buttonBox.center));
      await _play(tester, .2);
      expect(_state(tester).held, isTrue);

      // Quiet: back to Ground, and the loop starts over.
      await _play(tester, 2.7);
      expect(_state(tester).manualLive, isFalse);
      expect(_state(tester).held, isFalse);
      expect(_state(tester).pose.selected, 0);
      await _play(tester, 1.8);
      expect(_state(tester).pose.selected, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: every mark is whole, a tap chooses at once and the ticker sleeps',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const FourElementsClassPickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      expect(_state(tester).pose.cards[2].progress, 1);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_at(tester, _S.tile(2).center));
      await tester.pump();
      expect(_state(tester).pose.selected, 2);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
