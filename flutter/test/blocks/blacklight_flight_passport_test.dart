import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/blacklight_flight_passport/artwork.dart';
import 'package:native_cook_free_flutter/blocks/cards/blacklight_flight_passport/blacklight_flight_passport.dart';
import 'package:native_cook_free_flutter/blocks/cards/blacklight_flight_passport/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/blacklight_flight_passport/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

// The 402 × 874 design on the 393 × 852 test phone.
const _s = 393 / 402;
const _dy = (852 - 874 * _s) / 2;
Offset _screen(double x, double y) => Offset(x * _s, _dy + y * _s);

Future<BlacklightFlightPassportState> _open(
  WidgetTester tester, {
  bool reduced = false,
}) async {
  await preparePort(tester, loadResources: BfpArt.load);
  await tester.pumpWidget(
    portView(const BlacklightFlightPassportDemo(), reduced: reduced),
  );
  await tester.pump();
  return tester.state<BlacklightFlightPassportState>(
    find.byType(BlacklightFlightPassport),
  );
}

void main() {
  test('the timeline: routes fly, the light comes and goes', () {
    final f = BfpFrame();
    BfpMotion.frameAt(0, f);
    expect(f.uv, 0);
    expect(f.count, 1);
    expect(f.routes.every((r) => r == 1), isTrue);
    BfpMotion.frameAt(.9, f);
    expect(f.routes[0], 0);
    expect(f.count, 0);
    BfpMotion.frameAt(5.2, f);
    expect(f.uv, 1);
    expect(f.glow, 1);
    BfpMotion.frameAt(8, f);
    expect(f.uv, 0);
    expect(f.routes.every((r) => r == 1), isTrue);
  });

  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester, loadResources: BfpArt.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BlacklightFlightPassport(previewTime: t),
      loop: BlacklightFlightPassport.loop,
      between: [1.5, 4.1, 5.3, 7.2],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo clears the routes and starts flying them', (
    tester,
  ) async {
    final state = await _open(tester);
    final first = await framePixels(tester);
    await _frames(tester, .88);
    expect(state.frame.fade, lessThan(.01)); // the routes faded off by .85 s
    expect(state.frame.count, lessThan(.01));
    await _frames(tester, 1.12);
    expect(state.frame.routes[0], greaterThan(.5)); // the first flies from .9 s
    expect(state.frame.count, greaterThan(.3));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on Blacklight switches it on, another off', (
    tester,
  ) async {
    final state = await _open(tester);
    await tester.tapAt(_screen(200, 681));
    await _frames(tester, 2);
    expect(state.frame.uv, 1);
    expect(state.frame.glow, 1);
    await tester.tapAt(_screen(200, 681));
    await _frames(tester, 1.2);
    expect(state.frame.uv, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finger over the passport shines a torch', (tester) async {
    final state = await _open(tester);
    final gesture = await tester.startGesture(_screen(200, 400));
    await _frames(tester, .5);
    expect(state.driver.torch, greaterThan(.9));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.driver.tx, closeTo(200 + 40 / _s, .5));
    await gesture.up();
    await _frames(tester, 1);
    expect(state.driver.torch, lessThan(.01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds daylight and cross-fades on a tap', (
    tester,
  ) async {
    final state = await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_screen(200, 681));
    await _frames(tester, .3);
    expect(state.crossfade, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
