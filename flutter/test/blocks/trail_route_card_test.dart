import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/trail_route_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/trail_route_card/trail_route_card.dart';

import '../support/port_support.dart';

const _loop = TrailRouteCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TrailRouteCardBlockState _state(WidgetTester tester) =>
    tester.state(find.byType(TrailRouteCard));

void main() {
  test('the walk counts up, pops the flag and fades back', () {
    final s = TrailRouteCardState()..set(null, reduced: false);
    expect(s.share, 1);
    expect(s.ink, 0);
    s.set(2, reduced: false);
    expect(s.progress, inExclusiveRange(.3, .7));
    s.set(4.4, reduced: false);
    expect(s.progress, 1);
    expect(s.flag, greaterThan(1)); // it overshoots
    s.set(6.09, reduced: false);
    expect(s.ink, closeTo(0, .01));
    expect(TrailRouteCardMotion.distanceText(12.4), '12.4km');
    expect(TrailRouteCardMotion.durationText(285), '4h 45m');
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrailRouteCardPhoto.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: TrailRouteCard(previewTime: t)),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses the pill and starts the walk', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrailRouteCardPhoto.load);
    await tester.pumpWidget(portView(const TrailRouteCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.run, isNull);
    await _frames(tester, 2);
    expect(state.run, closeTo(2 - .94, .05));
    expect(state.drawn.progress, greaterThan(.1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the pill walks the trail, then the loop restarts', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrailRouteCardPhoto.load);
    var taps = 0;
    await tester.pumpWidget(
      portView(Center(child: TrailRouteCard(onDirections: () => taps++))),
    );
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, .3);
    final origin = tester.getTopLeft(find.byType(TrailRouteCard));
    await tester.tapAt(origin + const Offset(237, 211));
    await tester.pump();
    expect(taps, 1);
    expect(state.touched, isTrue);
    await _frames(tester, 1);
    expect(state.run, closeTo(1, .05));
    final clock = state.clock;
    await _frames(tester, 5.2);
    expect(state.run, isNull);
    expect(state.clock, clock); // the loop waits
    await _frames(tester, 2.1);
    expect(state.touched, isFalse);
    expect(state.clock, lessThan(.5));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TrailRouteCardPhoto.load);
    await tester.pumpWidget(
      portView(const TrailRouteCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
