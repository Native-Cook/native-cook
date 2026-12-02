import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/beam_shape_torch/artwork.dart';
import 'package:native_cook_free_flutter/blocks/sliders/beam_shape_torch/beam_shape_torch.dart';
import 'package:native_cook_free_flutter/blocks/sliders/beam_shape_torch/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/beam_shape_torch/driver.dart';
import 'package:native_cook_free_flutter/blocks/sliders/beam_shape_torch/motion.dart';

import '../support/port_support.dart';

typedef _M = BeamShapeTorchMotion;

BeamShapeTorchDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(BeamShapeTorch)) as dynamic).driver
        as BeamShapeTorchDriver;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The port screen (393 x 852, 62 pt status bar).
final _l = BeamShapeTorchLayout(393, 852, 62);

void main() {
  test(
    'the film focuses the beam, dims the light, closes into the island and rests',
    () {
      final k = BeamShapeTorchLook();
      _M.lookAt(0, k);
      expect([k.b, k.w, k.m, k.mw, k.press], everyElement(1.0));
      _M.lookAt(1.54, k);
      expect(k.w, closeTo(0, .01));
      expect(k.press, greaterThan(1.005));
      _M.lookAt(5.1, k);
      expect(k.b, lessThan(.01));
      _M.lookAt(6.3, k);
      expect(k.m, lessThan(.1));
      _M.lookAt(8.5, k);
      expect([k.b, k.w, k.m, k.mw, k.press], everyElement(1.0));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: BeamShapeTorchResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BeamShapeTorch(previewTime: t),
      loop: BeamShapeTorch.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a tap switches it off, a drag up turns it on, 2 s later it loops',
    (tester) async {
      await preparePort(tester, loadResources: BeamShapeTorchResources.load);
      await tester.pumpWidget(portView(const BeamShapeTorchDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final d = _driver(tester);
      await _play(tester, 2); // the first beat: the beam focuses to a spot
      expect(d.playing, isTrue);
      expect(d.look.w, lessThan(.3));
      expect(await framePixels(tester), isNot(equals(first)));

      // A tap on the capsule takes over and switches the light off.
      await tester.tapAt(Offset(_l.cx, _l.cap.center.dy));
      expect(d.playing, isFalse);
      await _play(tester, .4);
      expect(d.look.b, lessThan(.01));

      // A drag up brightens it by the distance (220 pt per full scale).
      final g = await tester.startGesture(Offset(_l.cx, 330));
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(0, -11),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(d.look.b, closeTo(110 / (220 * _l.scale), .02));
      await g.up(timeStamp: const Duration(milliseconds: 170));
      await _play(tester, .5);
      expect(d.look.b, greaterThan(.4));

      // Quiet for 2 s: it glides back to rest and the film starts again.
      await _play(tester, 3.5);
      expect(d.playing, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap outside closes it with a fade and the ticker sleeps',
    (tester) async {
      await preparePort(tester, loadResources: BeamShapeTorchResources.load);
      await tester.pumpWidget(
        portView(const BeamShapeTorchDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final d = _driver(tester);
      expect(d.look.m, 1);
      await tester.tapAt(const Offset(200, 760));
      await tester.pump();
      await _play(tester, .4);
      expect(d.look.m, 0);
      expect(d.accessibilityValue, 'Closed');
      await _play(tester, 3);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
