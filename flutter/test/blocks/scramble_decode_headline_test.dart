import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/scramble_decode_headline/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/scramble_decode_headline/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/scramble_decode_headline/scramble_decode_headline.dart';

import '../support/port_support.dart';

const _loop = ScrambleDecodeHeadlineMotion.loop;

Future<void> _font() async {
  final bytes = File(
    'lib/blocks/text/scramble_decode_headline/assets/SpaceGrotesk-Medium.ttf',
  ).readAsBytesSync();
  await (FontLoader(
    ScrambleDecodeHeadlineFont.family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

ScrambleDecodeHeadlineState _state(WidgetTester tester) =>
    tester.state(find.byType(ScrambleDecodeHeadline));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('advances match the bundled font', () {
    expect(ScrambleDecodeHeadlineFont.advance(' '), .255);
    expect(ScrambleDecodeHeadlineFont.advance('A'), .632);
    expect(ScrambleDecodeHeadlineMotion.charset.length, 75);
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _font);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ScrambleDecodeHeadline(previewTime: t),
      loop: _loop,
      between: [2, 4, 6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo scrambles its first windows', (tester) async {
    await preparePort(tester, loadResources: _font);
    await tester.pumpWidget(portView(const ScrambleDecodeHeadlineDemo()));
    await tester.pump();
    final state = _state(tester);
    final first = await framePixels(tester);
    expect(state.scrambledCount, 0);
    await _frames(tester, 40);
    expect(state.scrambledCount, greaterThan(0)); // "Always" at 0.5 s
    await _frames(tester, 80);
    expect(state.loopTime, closeTo(2, .02));
    expect(state.scrambledCount, greaterThan(0)); // "ething" at 1.6 s
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a tap decodes the whole headline, and 2 s later the loop restarts',
    (tester) async {
      await preparePort(tester, loadResources: _font);
      await tester.pumpWidget(portView(const ScrambleDecodeHeadlineDemo()));
      await tester.pump();
      await _frames(tester, 6);
      await tester.tapAt(const Offset(150, 360));
      await _frames(tester, 25);
      final state = _state(tester);
      expect(state.autoRunning, isFalse);
      // Every letter has turned (0.014 s apart) and the first have settled.
      expect(state.scrambledCount, greaterThan(20));
      await _frames(tester, 71);
      expect(state.scrambledCount, 0);
      await _frames(tester, 40);
      expect(state.autoRunning, isTrue);
      expect(state.loopTime, lessThan(.4));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a drag scrambles the letters under the finger', (tester) async {
    await preparePort(tester, loadResources: _font);
    await tester.pumpWidget(portView(const ScrambleDecodeHeadlineDemo()));
    await tester.pump();
    final gesture = await tester.startGesture(const Offset(60, 330));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = _state(tester);
    expect(state.scrambledCount, inExclusiveRange(0, state.states.length));
    await gesture.up();
    await _frames(tester, 40);
    expect(state.scrambledCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: _font);
    await tester.pumpWidget(
      portView(const ScrambleDecodeHeadlineDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).scrambledCount, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
