import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/dot_matrix_widgets/demo.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/dot_matrix_widgets/dot_matrix_widgets.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/dot_matrix_widgets/motion.dart';

import '../support/port_support.dart';

typedef _M = DotMatrixWidgetsMotion;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

DotMatrixWidgetsState _state(WidgetTester tester) =>
    tester.state(find.byType(DotMatrixWidgets));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _M.loop / 4, _M.loop / 2, _M.loop * 3 / 4, _M.loop]) {
      await pumpAt(tester, (t) => DotMatrixWidgets(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DotMatrixWidgets(previewTime: t),
      loop: _M.loop,
      between: [1.5, 2.9, 4.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo folds the widgets away', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DotMatrixWidgetsDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 1.4);
    final state = _state(tester);
    expect(state.clock, closeTo(1.4, .05));
    expect(_M.shown(6, state.clock), lessThan(1)); // the map folds first
    await _frames(tester, .6);
    expect(_M.shown(6, state.clock), 0);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag tilts the board and holds the film, which resumes 2 s later',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const DotMatrixWidgets()));
      await tester.pump();
      await _frames(tester, .5);
      final state = _state(tester);
      final held = state.clock;
      final gesture = await tester.startGesture(const Offset(196, 400));
      await tester.pump();
      await gesture.moveBy(const Offset(100, -100));
      await _frames(tester, .5);
      expect(state.touching, isTrue);
      expect(state.tilt.$1, closeTo(8, .01));
      expect(state.tilt.$2, closeTo(8, .01));
      expect(state.clock, closeTo(held, 1e-9));
      await gesture.up();
      await _frames(tester, 1.5);
      expect(state.clock, closeTo(held, 1e-9));
      expect(state.tilt.$1, lessThan(.01));
      await _frames(tester, 1);
      expect(state.clock, greaterThan(held + .3));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('without autoplay the ticker sleeps once the tilt has gone', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DotMatrixWidgets(autoPlay: false)));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.dragFrom(const Offset(196, 400), const Offset(-60, 40));
    await _frames(tester, 2.2);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DotMatrixWidgetsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => DotMatrixWidgets(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
