import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/neon_sign_flicker/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/neon_sign_flicker/neon_sign_flicker.dart';

import '../support/port_support.dart';

NeonSignFlickerState _state(WidgetTester tester) =>
    tester.state(find.byType(NeonSignFlicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('the shader loads', (tester) async {
    await tester.runAsync(
      () => ui.FragmentProgram.fromAsset(
        'lib/blocks/playground/neon_sign_flicker/neon_sign_wall.frag',
      ),
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NeonSignFlickerResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NeonSignFlicker(previewTime: t),
      loop: NeonSignFlicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('plays; a tap switches a word, a drag swings the sign', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NeonSignFlickerResources.load);
    await tester.pumpWidget(portView(const NeonSignFlickerDemo()));
    await tester.pump();
    await _play(tester, 2); // "open" lit at 0.5, the glass at 1.45
    final sim = _state(tester).engine.sim;
    expect(sim.on, [1, 0, 1]);
    expect(sim.words[0], greaterThan(.5));
    expect(sim.clock, closeTo(2, .05));

    // A tap on "open" switches it off and holds the script.
    final box = tester.getRect(find.byType(NeonSignFlicker));
    // "open" sits left of centre, a little above the panel's middle.
    await tester.tapAt(Offset(box.width / 2 - 90, box.height * .45 - 22));
    await _play(tester, .5);
    expect(sim.on[0], 0);
    expect(sim.hold, greaterThan(3));
    expect(sim.words[0], lessThan(.05));

    // A drag well below the hook swings the sign.
    final g = await tester.startGesture(
      Offset(box.width / 2, box.height * .55),
    );
    for (var i = 0; i < 12; i++) {
      await g.moveBy(const Offset(8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(sim.dragging, isTrue);
    expect(
      sim.theta,
      lessThan(-.1),
    ); // dragged right, below the hook: turns anticlockwise
    await g.up();
    await _play(tester, .3);
    expect(sim.dragging, isFalse);

    // After the hold the script starts over.
    await _play(tester, 4.5);
    expect(sim.hold, lessThanOrEqualTo(0));
    expect(sim.clock, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: dark and still, a tap fades a word in', (
    tester,
  ) async {
    await preparePort(tester, loadResources: NeonSignFlickerResources.load);
    await tester.pumpWidget(
      portView(const NeonSignFlickerDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(rest));
    final sim = _state(tester).engine.sim;
    expect(sim.on, [0, 0, 0]);
    await tester.tapAt(const Offset(393 / 2 - 90, 852 * .45 - 22));
    await _play(tester, 1);
    expect(sim.on[0], 1);
    expect(sim.theta, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
