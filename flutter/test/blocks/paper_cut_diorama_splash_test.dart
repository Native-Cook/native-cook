import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/paper_cut_diorama_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/paper_cut_diorama_splash/paper_cut_diorama_splash.dart';

import '../support/port_support.dart';

void main() {
  const loop = PaperCutDioramaSplash.loop;

  testWidgets('paper cut diorama: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PaperCutDioramaSplash(previewTime: t),
      loop: loop,
      between: [loop / 4, loop / 2, loop * 3 / 4],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paper cut diorama: the demo sways and flies, a drag tilts', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PaperCutDioramaSplashDemo()));
    await tester.pump();
    final state = tester.state<PaperCutDioramaSplashState>(
      find.byType(PaperCutDioramaSplash),
    );
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    // t = 2 s: past the sway, the camera is flying into the door.
    expect(state.drive.loopClock, closeTo(2, .05));
    expect(state.pose.scale[5], greaterThan(1.01), reason: 'the zoom began');
    // On into home.
    await tester.pump(const Duration(milliseconds: 1500));
    expect(state.pose.home, closeTo(1, 1e-6));

    // A drag takes over: the scene flies back out to the lit diorama and tilts.
    final g = await tester.startGesture(const Offset(200, 400));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await g.moveBy(
        const Offset(8, 0),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await tester.pump(const Duration(milliseconds: 600));
    expect(state.drive.auto, isFalse);
    expect(state.pose.tiltX, greaterThan(.3));
    expect(state.pose.home, closeTo(0, 1e-6));
    expect(state.pose.scale[5], closeTo(1, 1e-6));
    await g.up();
    // 2 s after the last touch the tilt levels and the loop restarts.
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.drive.auto, isTrue);
    expect(state.pose.tiltX, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paper cut diorama: reduced motion holds the lit diorama', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PaperCutDioramaSplashDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
