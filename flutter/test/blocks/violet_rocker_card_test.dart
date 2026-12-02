import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/violet_rocker_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/violet_rocker_card/violet_rocker_card.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

VioletRockerCardState _state(WidgetTester tester) =>
    tester.state(find.byType(VioletRockerCard));

/// The face's centre on screen (393-wide phone: design points are screen points).
Offset _face(VioletRockerCardState s, double y) {
  final f = VrcFrame();
  s.frameAt(s.now, f);
  return VrcProjection().set(f, f.rock, 18).point(0, y) + Offset(0, s.top);
}

void main() {
  test('the script flips eight times and cuts the camera twice', () {
    final f = VrcFrame();
    VrcMath.automatic(0.5, f);
    expect(f.n, 0);
    VrcMath.automatic(1.5, f);
    expect(f.n, closeTo(1, 1e-9));
    VrcMath.automatic(5, f);
    expect(f.scale, 2.7);
    VrcMath.automatic(7, f);
    expect(f.c, 1);
    VrcMath.automatic(9.99, f);
    expect(f.n, closeTo(0, 1e-9));
    expect(f.c, closeTo(0, 1e-9));
    final p = VrcProjection().set(f, f.rock, 18);
    final back = p.local(p.point(10, -40))!;
    expect(back.dx, closeTo(10, 1e-6));
    expect(back.dy, closeTo(-40, 1e-6));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VioletRockerCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => VioletRockerCard(previewTime: t),
      loop: VioletRockerCard.loop,
      between: [1.5, 5, 7],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns the light on within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VioletRockerCardResources.load);
    await tester.pumpWidget(portView(const VioletRockerCardDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    expect(_state(tester).frame.n, closeTo(1, .01));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap on a half rocks the face there; the loop resumes after the pause',
    (tester) async {
      await preparePort(tester, loadResources: VioletRockerCardResources.load);
      await tester.pumpWidget(portView(const VioletRockerCardDemo()));
      await tester.pump();
      final s = _state(tester);
      await tester.tapAt(_face(s, 80));
      await tester.pump();
      expect(s.manual, isTrue);
      await _frames(tester, .8);
      expect(s.frame.n, closeTo(1, .01));
      await tester.tapAt(_face(s, -80));
      await _frames(tester, .8);
      expect(s.frame.n, closeTo(0, .01));
      await _frames(tester, 2.2);
      expect(s.manual, isFalse);
      expect(tester.hasRunningAnimations, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion shows the overhead rest and toggles at once', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VioletRockerCardResources.load);
    await tester.pumpWidget(
      portView(const VioletRockerCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final s = _state(tester);
    expect(s.frame.n, 1);
    await tester.tapAt(_face(s, -80));
    await tester.pump();
    expect(s.reducedNight, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
