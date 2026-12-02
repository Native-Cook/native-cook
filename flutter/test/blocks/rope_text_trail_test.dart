import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/rope_text_trail/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/rope_text_trail/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/rope_text_trail/rope_text_trail.dart';

import '../support/port_support.dart';

const _loop = RopeTextTrailMotion.loop;

Future<void> _fonts() async {
  for (final (family, file) in [
    (RopeTextTrailMotion.regularFamily, 'InstrumentSerif-Regular.ttf'),
    (RopeTextTrailMotion.italicFamily, 'InstrumentSerif-Italic.ttf'),
  ]) {
    final bytes = File(
      'lib/blocks/text/rope_text_trail/assets/$file',
    ).readAsBytesSync();
    await (FontLoader(
      family,
    )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
  }
}

RopeTextTrailState _state(WidgetTester tester) =>
    tester.state(find.byType(RopeTextTrail));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _fonts);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RopeTextTrail(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts drawing its path', (tester) async {
    await preparePort(tester, loadResources: _fonts);
    await tester.pumpWidget(portView(const RopeTextTrailDemo()));
    await tester.pump();
    final state = _state(tester);
    final restX = state.rope.headX, restY = state.rope.headY;
    final first = await framePixels(tester);
    await _frames(tester, 120);
    expect(state.loopTime, closeTo(2, .02));
    // Past 1.5 s the head has left its resting place, up the right side.
    expect(state.rope.headY, lessThan(restY - 2));
    expect(
      (state.rope.headX - restX).abs() + (state.rope.headY - restY).abs(),
      greaterThan(4),
    );
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag pulls the head, and 2 s after release the loop starts again',
    (tester) async {
      await preparePort(tester, loadResources: _fonts);
      await tester.pumpWidget(portView(const RopeTextTrailDemo()));
      await tester.pump();
      await _frames(tester, 6);
      final gesture = await tester.startGesture(const Offset(200, 300));
      await tester.pump();
      final state = _state(tester);
      expect(state.dragging, isTrue);
      expect(state.autoRunning, isFalse);
      for (var i = 0; i < 30; i++) {
        await gesture.moveBy(const Offset(-4, 3));
        await tester.pump(const Duration(microseconds: 16667));
      }
      // The head glides onto the finger (80, 390).
      expect(state.rope.headX, closeTo(80, 12));
      expect(state.rope.headY, closeTo(390, 12));
      await gesture.up();
      await tester.pump();
      expect(state.dragging, isFalse);
      await _frames(tester, 90);
      expect(state.autoRunning, isFalse);
      await _frames(tester, 40);
      expect(state.autoRunning, isTrue);
      expect(state.loopTime, lessThan(.5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: _fonts);
    await tester.pumpWidget(portView(const RopeTextTrailDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
