import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/dual_range_histogram/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/dual_range_histogram/dual_range_histogram.dart';
import 'package:native_cook_free_flutter/blocks/sliders/dual_range_histogram/motion.dart';

import '../support/port_support.dart';

DualRangeHistogramState _state(WidgetTester tester) =>
    tester.state(find.byType(DualRangeHistogram));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the film and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DualRangeHistogram(previewTime: t),
      loop: DualRangeHistogramMotion.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drags the low thumb down', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const DualRangeHistogramDemo()));
    await tester.pump();
    final state = _state(tester);
    final rest = state.engine.count.target;
    await _frames(tester, 120);
    final f = state.engine.frame;
    expect(f.low, lessThan(state.engine.restLow - .08));
    expect(state.engine.count.target, greaterThan(rest));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag moves the high thumb, a toggle morphs the bars', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DualRangeHistogram(autoPlay: false)),
    );
    await tester.pump();
    final state = _state(tester);
    final box = tester.getTopLeft(find.byType(DualRangeHistogram));
    final e = state.engine;
    final highX = e.inset + e.frame.high * e.span;
    final y = tester.getSize(find.byType(DualRangeHistogram)).height;
    // The range starts under the title; find the track row from the engine's layout.
    final start = box + Offset(20 + highX, 0);
    final trackY = _trackY(state);
    final gesture = await tester.startGesture(Offset(start.dx, trackY));
    await _frames(tester, 6);
    expect(e.frame.pressHigh, greaterThan(.5));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-6, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _frames(tester, 90);
    expect(e.frame.high, lessThan(e.restHigh - .1));
    expect(y, greaterThan(0));

    final before = e.count.target;
    await tester.tapAt(Offset(_switchX(state), _switchY(state)));
    await _frames(tester, 60);
    expect(state.amenities[0], isTrue);
    expect(e.count.target, lessThan(before));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const DualRangeHistogramDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}

double _trackY(DualRangeHistogramState s) => s.trackCenterY;
double _switchX(DualRangeHistogramState s) => s.switchCenter(0).dx;
double _switchY(DualRangeHistogramState s) => s.switchCenter(0).dy;
