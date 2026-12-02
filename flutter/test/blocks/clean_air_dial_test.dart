import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/clean_air_dial/clean_air_dial.dart';
import 'package:native_cook_free_flutter/blocks/sliders/clean_air_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/clean_air_dial/motion.dart';

import '../support/port_support.dart';

typedef _M = CadMotion;
typedef _T = CadTheme;

CleanAirDialState _state(WidgetTester tester) =>
    tester.state(find.byType(CleanAirDial));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// A pin pixel on the 393 pt phone.
Offset _pt(double x, double y) {
  const scale = 393 / _T.refW;
  return Offset((x - _T.x0) * _T.s * scale, (y * _T.s + _T.y0) * scale);
}

void main() {
  test(
    'the film turns up to High, cleans the air and returns, phase closing',
    () {
      final f = CadFrame();
      _M.frameAt(0, 0, f);
      expect(f.g, 12);
      _M.frameAt(2, 0, f);
      expect(f.g, closeTo(21, .01));
      _M.frameAt(4.5, 0, f);
      expect(_M.pmOf(f.f), lessThan(6.5));
      _M.frameAt(8.99, 0, f);
      expect(f.g, 12);
      expect(f.f, closeTo(0, .01));
      expect((_M.loopPhi(_M.loop) / _M.tau) % 1, closeTo(0, 1e-9));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CleanAirDial(previewTime: t),
      loop: _M.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag on the ring sets the speed, 2 s later it goes home and loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const CleanAirDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: up to High
      expect(_state(tester).frame.g, greaterThan(18));
      expect(await framePixels(tester), isNot(equals(first)));

      // Drag round the ring from the top round to tick 20 and let go: High.
      final g = await tester.startGesture(_pt(_T.dialX, _T.dialY - 258));
      await tester.pump();
      expect(_state(tester).driver.mode, 2);
      for (var i = 1; i <= 12; i++) {
        final a = i / 12 * 2.1;
        await g.moveTo(
          _pt(_T.dialX + 258 * math.sin(a), _T.dialY - 258 * math.cos(a)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pump();
      expect(_state(tester).driver.level, 2);

      // A tap on Timer starts it.
      await tester.tapAt(_pt(_T.chipX[1], _T.chipY));
      await tester.pump();
      expect(_state(tester).driver.timer, isTrue);

      await _play(tester, 12);
      expect(_state(tester).driver.mode, 0);
      expect(_state(tester).driver.timer, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no loop, a change lands at once', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const CleanAirDialDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_pt(_T.chipX[0] + 36, _T.chipY - 13)); // the up arrow
    await _play(tester, .6);
    expect(_state(tester).driver.level, 2);
    expect(_state(tester).frame.g, 21);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
