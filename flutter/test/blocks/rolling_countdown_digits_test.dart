import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/rolling_countdown_digits/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/rolling_countdown_digits/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/rolling_countdown_digits/rolling_countdown_digits.dart';

import '../support/port_support.dart';

const _loop = RollingCountdownDigitsMotion.loop;

Future<void> _anton() async {
  final file = File(
    'lib/blocks/text/rolling_countdown_digits/assets/Anton-Regular.ttf',
  );
  await (FontLoader(RollingCountdownDigitsFont.family)
        ..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync()))))
      .load();
}

RollingCountdownDigitsState _state(WidgetTester tester) =>
    tester.state(find.byType(RollingCountdownDigits));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _anton);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RollingCountdownDigits(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo ticks down', (tester) async {
    await preparePort(tester, loadResources: _anton);
    await tester.pumpWidget(portView(const RollingCountdownDigitsDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).digits, [0, 1, 0, 2]);
    await _frames(tester, 120);
    expect(_state(tester).loopTime, closeTo(2, .02));
    expect(_state(tester).digits, [0, 1, 0, 0]);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag up adds seconds, and 2 s later the loop starts over', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _anton);
    await tester.pumpWidget(portView(const RollingCountdownDigitsDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final gesture = await tester.startGesture(const Offset(196, 420));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = _state(tester);
    expect(state.manual, isTrue);
    expect(state.shown, 64);
    await gesture.up();
    await _frames(tester, 30);
    expect(state.digits, [0, 1, 0, 4]);
    await tester.pump(const Duration(seconds: 2));
    await _frames(tester, 30);
    expect(state.shown, RollingCountdownDigitsMotion.rest);
    await _frames(tester, 30);
    expect(state.manual, isFalse);
    expect(state.loopTime, lessThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: _anton);
    await tester.pumpWidget(
      portView(const RollingCountdownDigitsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).digits, [0, 1, 0, 2]);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
