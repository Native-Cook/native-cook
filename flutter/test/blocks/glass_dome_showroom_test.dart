import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/glass_dome_showroom/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/glass_dome_showroom/glass_dome_showroom.dart';
import 'package:native_cook_free_flutter/blocks/details/glass_dome_showroom/motion.dart';

import '../support/port_support.dart';

const _loop = GlassDomeShowroomMotion.loop;

dynamic _s(WidgetTester tester) => tester.state(find.byType(GlassDomeShowroom));
double _phi(WidgetTester tester) {
  final s = _s(tester);
  return s.phi(s.clock) as double;
}

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GlassDomeShowroomResources.load);
    for (final t in [0.0, 1.8, 4.5, 7.2, _loop]) {
      await pumpAt(tester, (t) => GlassDomeShowroom(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassDomeShowroom(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts its first step at 1.5 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassDomeShowroomResources.load);
    await tester.pumpWidget(portView(const GlassDomeShowroomDemo()));
    await tester.pump();
    expect(_phi(tester), 0);
    await _frames(tester, 1.4);
    expect(_phi(tester), 0);
    await _frames(tester, .6);
    expect(_phi(tester), greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe moves one car; a heart tap likes it; it settles', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassDomeShowroomResources.load);
    await tester.pumpWidget(portView(const GlassDomeShowroom()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(300, 500));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(Offset(300 - 20.0 * i, 500));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await _frames(tester, 1.6);
    expect(_phi(tester), closeTo(1, .001));
    // The heart of the middle jar (floor line 852 - 34 - 136 = 682).
    final floor = 852 - portInsets.bottom - 136;
    await tester.tapAt(
      Offset(
        196.5 + GlassDomeShowroomMotion.heartX,
        floor + GlassDomeShowroomMotion.heartY,
      ),
    );
    await tester.pump();
    expect(_s(tester).liked(1) as bool, isTrue);
    // 2 s later it springs back to the first car, then rests.
    await _frames(tester, 4);
    expect(_phi(tester), closeTo(0, .001));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first car', (tester) async {
    await preparePort(tester, loadResources: GlassDomeShowroomResources.load);
    await tester.pumpWidget(
      portView(const GlassDomeShowroomDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
