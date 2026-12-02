import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/newton_cradle_swing/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/newton_cradle_swing/newton_cradle_swing.dart';

import '../support/port_support.dart';

const _loop = NewtonCradleSwing.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

NewtonCradleSwingState _state(WidgetTester tester) =>
    tester.state(find.byType(NewtonCradleSwing));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => NewtonCradleSwing(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => NewtonCradleSwing(previewTime: t),
      loop: _loop,
      between: [1.6, 2.0, 3.3, 5.0],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pulls ball 1 and lets it go', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const NewtonCradleSwingDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.frame.angles[0], 0);
    await _frames(tester, 2);
    expect(state.frame.angles[0], lessThan(-.2));
    expect(state.frame.status ~/ 1000, greaterThan(0));
    await _frames(tester, .5);
    expect(state.frame.angles[4], greaterThan(.05));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('pulling the right ball out and letting go swings the cradle', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const NewtonCradleSwing(autoPlay: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    final state = _state(tester);
    final g = state.geo!;
    final start = Offset(g.xs[4], g.restY);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(start + Offset(5.0 * i, -1.0 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(state.mode, 1);
    expect(state.frame.angles[4], greaterThan(.1));
    expect(state.frame.angles[0], 0);
    await gesture.up();
    await _frames(tester, 1);
    expect(state.sim.hits, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const NewtonCradleSwingDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => NewtonCradleSwing(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
