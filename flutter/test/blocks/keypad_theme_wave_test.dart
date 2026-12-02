import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/keypad_theme_wave/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/keypad_theme_wave/driver.dart';
import 'package:native_cook_free_flutter/blocks/pickers/keypad_theme_wave/keypad_theme_wave.dart';
import 'package:native_cook_free_flutter/blocks/pickers/keypad_theme_wave/motion.dart';

import '../support/port_support.dart';

typedef _M = KeypadThemeWaveModel;

KeypadThemeWaveDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(KeypadThemeWave)) as dynamic).driver
        as KeypadThemeWaveDriver;

KeypadThemeWaveScene _scene(WidgetTester tester) =>
    (tester.state(find.byType(KeypadThemeWave)) as dynamic).scene
        as KeypadThemeWaveScene;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test(
    'the loop glides Classic → Marigold → Lilac → Mint → Classic and the calculator adds up',
    () {
      expect(_M.autoScroll(0).$1, 1);
      expect(_M.autoScroll(2.9).$1, closeTo(3, .01));
      expect(_M.autoScroll(9.99).$1, closeTo(1, 1e-3));
      expect([for (final c in _M.autoChanges) c.to], [3, 4, 6, 1]);
      final calc = KeypadThemeWaveCalc();
      for (final k in ['7', '+', '5', '=']) {
        calc.press(k);
      }
      expect(calc.display, '12');
      calc.press('÷');
      calc.press('0');
      calc.press('=');
      expect(calc.display, 'Error');
      expect(KeypadThemeWaveCalc.format(-1 / 3), '−0.333333');
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => KeypadThemeWave(previewTime: t),
      loop: KeypadThemeWave.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'plays by itself; keys calculate, a swatch sends a wave, 2 s later it goes home and loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const KeypadThemeWaveDemo()));
      await tester.pump(); // the ticker's zero
      await _frames(tester, 2);
      // The first beat: at 1 s the strip glides towards Marigold and its wave starts at 1.15 s.
      expect(_scene(tester).scroll, greaterThan(2.5));
      expect(_scene(tester).changes.single.to, 3);

      final d = _driver(tester);
      // "7" (row 0, column 1) then "+", "5", "=".
      final g = KeypadThemeWaveGeo(393, 852, 62, 34);
      for (final (r, c) in [(0, 1), (3, 4), (1, 2), (3, 3)]) {
        await tester.tapAt(Offset(g.keyX(c), g.keyY(r)));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(d.manual, isTrue);
      expect(d.calc.display, '12');

      // A tap on the swatch right of the centre picks it and sends a wave from the right.
      final before = d.applied;
      await tester.tapAt(Offset(g.cx + _M.swatchX(1), g.stripY));
      await tester.pump();
      expect(d.applied, _M.mod(before + 1));
      expect(d.changes.last.dir, 1);
      await _frames(tester, 1);
      expect(_scene(tester).scroll, closeTo(4, .05));

      // Quiet for 2 s: the display clears and the strip glides home; 1.4 s later the loop restarts.
      await _frames(tester, 1.2);
      expect(d.calc.display, '0');
      expect(d.applied, _M.home);
      await _frames(tester, 1.5);
      expect(d.manual, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a drag across the strip snaps to a swatch and sends its wave', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KeypadThemeWave(autoPlay: false)));
    await tester.pump();
    final g = KeypadThemeWaveGeo(393, 852, 62, 34);
    final d = _driver(tester);
    final gesture = await tester.startGesture(Offset(g.cx, g.stripY));
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(
        const Offset(-7, 0),
        timeStamp: Duration(milliseconds: 40 * i),
      );
      await tester.pump(const Duration(milliseconds: 40));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 600));
    await tester.pump();
    expect(d.applied, _M.home + 3); // 2 swatches dragged + one carried by the flick
    await _frames(tester, 2);
    expect(_scene(tester).scroll, closeTo(_M.home + 3, .01));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds; a swatch cross-fades', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const KeypadThemeWaveDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final g = KeypadThemeWaveGeo(393, 852, 62, 34);
    await tester.tapAt(Offset(g.cx + _M.swatchX(1), g.stripY));
    await tester.pump();
    await _frames(tester, 1);
    expect(_driver(tester).applied, _M.home + 1);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
