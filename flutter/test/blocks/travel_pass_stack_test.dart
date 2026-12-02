import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/travel_pass_stack/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/travel_pass_stack/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/travel_pass_stack/travel_pass_stack.dart';

import '../support/port_support.dart';

const _loop = TravelPassStackMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TravelPassStackState _state(WidgetTester tester) =>
    tester.state(find.byType(TravelPassStack));

void main() {
  test('the loop drags two cards up, snaps, and comes back', () {
    final sim = TpsSimulation()..replay(3, 2);
    expect(sim.scroll, closeTo(2, .02));
    sim.replay(_loop - .01, 2);
    expect(sim.scroll, closeTo(0, .02));
    final place = TpsPlacement()..set(-1, 0);
    expect(place.scale, closeTo(.81, 1e-9));
    expect(place.opacity, closeTo(.7, 1e-9));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TravelPassStackPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: TravelPassStack(previewTime: t)),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drags the stack up', (tester) async {
    await preparePort(tester, loadResources: TravelPassStackPhotos.load);
    await tester.pumpWidget(portView(const TravelPassStackDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.sim.scroll, 0);
    await _frames(tester, 2);
    expect(state.sim.scroll, greaterThan(1.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag scrolls and snaps, a tap opens, the loop resumes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TravelPassStackPhotos.load);
    final selected = <int>[], opened = <int>[];
    await tester.pumpWidget(
      portView(
        Center(
          child: TravelPassStack(
            autoPlay: false,
            onSelect: selected.add,
            onOpen: opened.add,
          ),
        ),
      ),
    );
    await tester.pump();
    final state = _state(tester);
    final origin = tester.getTopLeft(find.byType(TravelPassStack));
    final gesture = await tester.startGesture(origin + const Offset(175, 400));
    for (var i = 0; i < 12; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.sim.scroll, greaterThan(.9));
    await gesture.up();
    await _frames(tester, 1.5);
    expect(selected, isNotEmpty);
    expect(state.sim.scroll, closeTo(selected.last.toDouble(), .01));
    await tester.tapAt(origin + const Offset(175, 300));
    await tester.pump();
    expect(opened, isNotEmpty);
    await _frames(tester, 2.5);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TravelPassStackPhotos.load);
    await tester.pumpWidget(
      portView(const TravelPassStackDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
