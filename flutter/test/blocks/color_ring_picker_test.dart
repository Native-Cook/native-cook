import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/color_ring_picker/color_ring_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/color_ring_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/color_ring_picker/motion.dart';

import '../support/port_support.dart';

typedef _K = ColorRingPickerMetrics;

ColorRingPickerState _state(WidgetTester tester) =>
    tester.state(find.byType(ColorRingPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFF121417),
  child: SizedBox.expand(child: ColorRingPicker(previewTime: t)),
);

/// Centre of slot [i] on screen.
Offset _slot(WidgetTester tester, int i) {
  final box = tester.getTopLeft(
    find.byWidgetPredicate(
      (w) => w is SizedBox && w.width == _K.box && w.height == _K.box,
    ),
  );
  const r = _K.radius, c = _K.box / 2;
  final a = i / 16 * 2 * math.pi - math.pi / 2;
  return box + Offset(c + r * math.cos(a), c + r * math.sin(a));
}

void main() {
  test('the film makes six picks and comes back to the first colour', () {
    final m = ColorRingPickerModel(16, 1);
    for (final (t, sel) in const [
      (0.5, 1),
      (1.1, 3),
      (2.3, 9),
      (3.4, 5),
      (4.5, 15),
      (5.7, 8),
      (7.9, 1),
    ]) {
      m.film(t);
      expect(m.selected, sel, reason: 't = $t');
    }
    m.film(7.99);
    expect(m.lift[1].value(7.99), closeTo(1, 1e-4));
    expect(m.lift[8].value(7.99), closeTo(0, 1e-4));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(tester, widgetAt: _stage, loop: _K.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a tap picks a colour, 2 s later the loop starts over',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const ColorRingPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: a pick at 1 s
      expect(_state(tester).shown.selected, 3);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 6);
      expect(_state(tester).shown.selected, 1);

      await tester.tapAt(_slot(tester, 12));
      await tester.pump();
      expect(_state(tester).owned, isTrue);
      expect(_state(tester).shown.selected, 12);
      await _play(tester, 1);
      expect(_state(tester).shown.selected, 12);
      // 2 s after the touch it goes back to the first colour, then the film runs again.
      await _play(tester, 1.2);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).shown.selected, 1);
      await _play(tester, 1.2);
      expect(_state(tester).shown.selected, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: no loop, a tap swaps at once', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ColorRingPickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_slot(tester, 5));
    await tester.pump();
    expect(_state(tester).shown.selected, 5);
    await _play(tester, .1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.pumpWidget(const SizedBox());
  });
}
