import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/dot_cloud_digits/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/dot_cloud_digits/dot_cloud_digits.dart';
import 'package:native_cook_free_flutter/blocks/text/dot_cloud_digits/motion.dart';

import '../support/port_support.dart';

const _loop = DotCloudMotion.loop;

Future<void> _loadFont() async {
  final bytes = File(
    'lib/blocks/text/dot_cloud_digits/assets/Poppins-SemiBold.ttf',
  ).readAsBytesSync();
  await (FontLoader(
    'DotCloudDigitsPoppinsSemiBold',
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

DotCloudDigitsState _state(WidgetTester tester) =>
    tester.state(find.byType(DotCloudDigits));

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the figures are outlined by 150 letters each', () {
    final shapes = DotCloudShapes(dotCloudSamples, const Size(393, 852));
    for (final t in shapes.targets) {
      expect(t.length, DotCloudMotion.particles);
    }
    expect(shapes.words.first.join(), 'TWENTYNINE');
    expect(shapes.scale, greaterThan(100));
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _loadFont);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DotCloudDigits(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo scatters 29 towards 12', (tester) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(portView(const DotCloudDigitsDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final state = _state(tester);
    expect(state.shown(state.now).tau, isNull);
    await _frames(tester, 120);
    final s = state.shown(state.now);
    expect((s.a, s.b), (0, 1));
    expect(s.tau, closeTo(.8, .02));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap moves on, a drag pushes, 2 s later the loop is back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(portView(const DotCloudDigitsDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    var s = state.shown(state.now);
    expect((s.a, s.b), (0, 1));
    expect(s.tau, closeTo(0, .02));

    await _frames(tester, 60);
    final gesture = await tester.startGesture(const Offset(196, 380));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(4, 0));
      await _frames(tester, 1);
    }
    await _frames(tester, 20);
    expect(state.push, greaterThan(.9));
    await gesture.up();
    await _frames(tester, 80);
    expect(state.push, 0);
    expect(state.to, 1);
    await _frames(tester, 50); // 2 s after the release: back to 29
    s = state.shown(state.now);
    expect((s.a, s.b), (1, 0));
    await _frames(tester, 120);
    s = state.shown(state.now);
    expect((s.a, s.b, s.tau), (0, 0, null)); // the loop's first rest
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest; a tap cross-fades', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(
      portView(const DotCloudDigitsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(196, 400));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(_state(tester).shown(_state(tester).now).fade, closeTo(.5, .05));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).to, 1);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
