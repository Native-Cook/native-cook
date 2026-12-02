import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/elastic_string_quiz/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/elastic_string_quiz/elastic_string_quiz.dart';
import 'package:native_cook_free_flutter/blocks/inputs/elastic_string_quiz/motion.dart';

import '../support/port_support.dart';

const _loop = ElasticStringQuizMotion.LOOP;

ElasticStringQuizState _state(WidgetTester tester) =>
    tester.state(find.byType(ElasticStringQuiz));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// A canvas point (402 × 874 design) on the 393 × 852 phone.
Offset _screen(double x, double y) {
  const scale = 393 / 402;
  const dy = (852 / scale - 874) / 2;
  return Offset(x * scale, (y + dy) * scale);
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ElasticStringQuizResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ElasticStringQuiz(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pulls the first cord and fires', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ElasticStringQuizResources.load);
    await tester.pumpWidget(portView(const ElasticStringQuizDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 114);
    final state = _state(tester);
    expect(state.engine.auto, isTrue);
    expect(state.engine.phase, closeTo(1.9, .03));
    expect(state.frame.pulseFrac[2], greaterThanOrEqualTo(0));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on a wrong bead snaps its cord, then the film returns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ElasticStringQuizResources.load);
    await tester.pumpWidget(portView(const ElasticStringQuizDemo()));
    await tester.pump();
    await _frames(tester, 12);
    final state = _state(tester);
    await tester.tapAt(_screen(201, 640));
    await tester.pump();
    expect(state.engine.auto, isFalse);
    await _frames(tester, 40);
    // "drift" is not "gather": the middle cord snaps.
    expect(state.frame.e.snapT[1], lessThan(ElasticStringQuizMotion.POS / 2));
    for (var i = 0; i < 160; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.engine.auto, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ElasticStringQuizResources.load);
    await tester.pumpWidget(
      portView(const ElasticStringQuizDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
