import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/paddock_widget_bento/demo.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/paddock_widget_bento/motion.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/paddock_widget_bento/paddock_widget_bento.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/paddock_widget_bento/scene.dart';

import '../support/port_support.dart';

const _loop = PaddockWidgetBento.loop;
const _s = 393 / 402;

PaddockWidgetBentoState _state(WidgetTester tester) =>
    tester.state(find.byType(PaddockWidgetBento));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('the quarters paint and the loop closes', (tester) async {
    await preparePort(tester, loadResources: PaddockWidgetBentoResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PaddockWidgetBento(previewTime: t), t);
    }
    // Pit stop, full peel and the lifted yellow card: the quarters 2.25 and 4.5 rest like t = 0.
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PaddockWidgetBento(previewTime: t),
      loop: _loop,
      between: [.9, 3.3, 5.6],
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the untouched demo starts the pit stop by itself', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PaddockWidgetBentoResources.load);
    await tester.pumpWidget(portView(const PaddockWidgetBentoDemo()));
    await tester.pump();
    final rest = await framePixels(tester);
    await _frames(tester, .85);
    final state = _state(tester);
    expect(state.look.frame.phase, PwbPhase.pitStop);
    expect(state.look.pit, greaterThan(.2));
    expect(await framePixels(tester), isNot(equals(rest)));
    await _frames(tester, 1.2);
    expect(state.look.pit, greaterThan(1.4));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'holding the violet card for 320 ms and dragging it down moves it to the last slot',
    (tester) async {
      await preparePort(
        tester,
        loadResources: PaddockWidgetBentoResources.load,
      );
      await tester.pumpWidget(portView(const PaddockWidgetBentoDemo()));
      await tester.pump();
      final state = _state(tester);
      final gesture = await tester.startGesture(
        const Offset(103 * _s, 85.5 * _s),
      );
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 300));
      expect(state.controller.isDragging, isTrue);
      expect(state.controller.isEditing, isTrue);
      for (var i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(0, 15 * _s));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 700));
      expect(state.controller.order, [
        PwbCard.reflex,
        PwbCard.homeCards,
        PwbCard.laps,
      ]);
      expect(state.look.frame.handles, 1); // still arranging until Done
      await tester.tapAt(const Offset(317 * _s, 85.5 * _s)); // Done
      await tester.pump(const Duration(milliseconds: 700));
      expect(state.controller.isEditing, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: PaddockWidgetBentoResources.load);
    await tester.pumpWidget(
      portView(const PaddockWidgetBentoDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
