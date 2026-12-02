import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/engine.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/reeded_glass_reveal/reeded_glass_reveal.dart';

import '../support/port_support.dart';

const _loop = ReededGlassReveal.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

RgrEngine _engine(WidgetTester tester) =>
    tester.state<ReededGlassRevealState>(find.byType(ReededGlassReveal)).engine;

// The test phone: 393 wide, 852 tall, bottom inset 34, scale 393 / 402.
const _s = 393 / 402;
double _y(double v) => 852 - 34 - (874 - 34 - v) * _s;
final _swap = Offset(334.5 * _s, _y(520.9));

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RgrResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ReededGlassReveal(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo fades in and combs the glass to the middle', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RgrResources.load);
    await tester.pumpWidget(portView(const ReededGlassRevealDemo()));
    await tester.pump();
    final engine = _engine(tester);
    expect(engine.contentOpacity, 0);
    await _frames(tester, 2);
    expect(engine.contentOpacity, 1);
    expect(engine.playing, isTrue);
    // The front starts at loop time 0.8 s and parks halfway at 1.6 s.
    expect(engine.look.front, greaterThan(engine.g.width * .2));
    expect(engine.look.depths[0], lessThan(.5));
    expect(engine.look.depths[21], greaterThan(.9));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the swap button clears the glass, then the loop returns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RgrResources.load);
    await tester.pumpWidget(portView(const ReededGlassRevealDemo()));
    await tester.pump();
    final engine = _engine(tester);
    await _frames(tester, .6);
    expect(engine.contentOpacity, 1);
    await tester.tapAt(_swap);
    await tester.pump();
    await _frames(tester, .1);
    expect(engine.playing, isFalse);
    expect(engine.targetRevealed, isTrue);
    await _frames(tester, 1.9);
    expect(engine.look.front, greaterThan(engine.g.width));
    expect(engine.look.mean, lessThan(.1));
    await _frames(tester, 4);
    expect(engine.playing, isTrue);
    expect(
      engine.loopT,
      lessThan(4),
    ); // restarted ~3 s after the tap, not 6.6 s in
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag across the portrait pulls the front with the finger', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RgrResources.load);
    await tester.pumpWidget(portView(const ReededGlassRevealDemo()));
    await tester.pump();
    final engine = _engine(tester);
    await _frames(tester, .6);
    final gesture = await tester.startGesture(const Offset(40, 300));
    for (var i = 1; i <= 20; i++) {
      await gesture.moveBy(
        const Offset(16, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(engine.live.mode, RgrMode.drag);
    expect(engine.live.fx, greaterThan(250));
    await gesture.up(timeStamp: const Duration(milliseconds: 340));
    await _frames(tester, 1.2);
    expect(engine.live.target, engine.g.front1);
    expect(engine.revealed, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the masked rest frame', (tester) async {
    await preparePort(tester, loadResources: RgrResources.load);
    await tester.pumpWidget(
      portView(const ReededGlassRevealDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 1);
    expect(tester.hasRunningAnimations, isFalse);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(rest));
    final engine = _engine(tester);
    expect(engine.playing, isFalse);
    expect(engine.look.mean, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
