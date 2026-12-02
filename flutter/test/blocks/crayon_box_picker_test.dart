import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/crayon_box_picker/crayon_box_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/crayon_box_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/crayon_box_picker/engine.dart';
import 'package:native_cook_free_flutter/blocks/pickers/crayon_box_picker/motion.dart';

import '../support/port_support.dart';

typedef _M = CbpMotion;

CrayonBoxPickerState _state(WidgetTester tester) =>
    tester.state(find.byType(CrayonBoxPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the script: Tangerine then Sky, the loop closes', () {
    expect(_M.loopPick(0).$1, -1);
    expect(_M.loopPick(1.8).$1, _M.tangerine);
    expect(_M.loopPick(3).$2.phase, 3);
    expect(_M.loopPick(6.5).$1, _M.sky);
    expect(_M.loopSwatch(0), _M.loopSwatch(_M.loop - 1e-6));
    expect(_M.loopColour(5).$2, _M.tangerine);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CrayonBoxPicker(previewTime: t),
      loop: _M.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag pulls a crayon out and picks it; 2 s later the loop returns',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const CrayonBoxPickerDemo()));
      await tester.pump();
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // Tangerine is being pulled at 1.2 s
      final s = _state(tester);
      expect(s.engine.mode, CbpMode.auto);
      expect(_M.loopPick(s.engine.loopT).$1, _M.tangerine);
      expect(await framePixels(tester), isNot(equals(first)));

      // drag Lemon (back row, index 2) straight up and let go: it is picked
      await _play(tester, 1.7); // past the Tangerine pull
      final g = s.engine;
      final geo = CbpLayout(portScreen, portInsets).geo;
      final slot = geo.slot(2);
      final start = Offset(slot.$1, geo.rimY - slot.$4 + 10);
      expect(geo.crayonAt(start.dx, start.dy), 2);
      final gesture = await tester.startGesture(start);
      await tester.pump(const Duration(milliseconds: 16));
      for (var i = 1; i <= 20; i++) {
        await gesture.moveTo(start - Offset(0, i * 8.0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(g.mode, CbpMode.user);
      expect(g.active, 2);
      expect(g.pull(g.now), greaterThan(.75));
      await gesture.up();
      await _play(tester, 2.6);
      expect(s.shownColour, 2);
      // 2 s quiet + 0.8 s fade back: the loop starts over
      await _play(tester, 3.2);
      expect(g.mode, CbpMode.auto);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a short pull springs back without picking', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const CrayonBoxPickerDemo()));
    await tester.pump();
    final s = _state(tester);
    final geo = CbpLayout(portScreen, portInsets).geo;
    final slot = geo.slot(9);
    final start = Offset(slot.$1, geo.rimY - 10);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 4; i++) {
      await gesture.moveTo(start - Offset(0, i * 6.0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _play(tester, 1);
    expect(s.engine.active, -1);
    expect(s.shownColour, _M.sky);
    await _play(tester, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: a still at rest', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const CrayonBoxPickerDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).shownColour, _M.sky);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
