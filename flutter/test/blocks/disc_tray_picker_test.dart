import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/disc_tray_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/disc_tray_picker/disc_tray_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/disc_tray_picker/motion.dart';

import '../support/port_support.dart';

typedef _K = DiscTrayPickerMetrics;

DiscTrayPickerState _state(WidgetTester tester) =>
    tester.state<DiscTrayPickerState>(find.byType(DiscTrayPicker));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFFEFEFEF),
  child: Center(child: DiscTrayPicker(previewTime: t)),
);

/// Where a point of the 330 × 612 component lands in the demo.
Offset _at(WidgetTester tester, Offset p) =>
    tester.getTopLeft(find.byType(DiscTrayPicker)) + p;

void main() {
  test(
    'the film loads Crimson Static, Aqua Motel, Silver Tide, then empties the tray',
    () {
      final m = DiscTrayModel(6, null);
      for (final (t, disc) in const [
        (0.5, null),
        (1.5, 1),
        (3.5, 5),
        (5.5, 4),
        (7.5, null),
      ]) {
        m.film(t);
        expect(m.loaded, disc, reason: 't = $t');
      }
      m.film(2.0);
      expect(m.flight[1].value(2.0), 1);
      expect(m.printAngle(1, 2.0), greaterThan(0)); // turning in the tray
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(tester, widgetAt: _stage, loop: DiscTrayPicker.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap loads a disc, a tap on the tray sends it back, 2 s later it loops',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const DiscTrayPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: Crimson Static is in the tray
      expect(_state(tester).loaded, 1);
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(_at(tester, DiscTrayPickerState.slot(0)));
      await _play(tester, .8);
      expect(_state(tester).owned, isTrue);
      expect(_state(tester).loaded, 0);
      await tester.tapAt(_at(tester, const Offset(_K.wellX, _K.wellY)));
      await _play(tester, .8);
      expect(_state(tester).loaded, isNull);

      // Quiet for 2 s and 0.7 s more: the loop starts over.
      await _play(tester, 2.2);
      expect(_state(tester).owned, isFalse);
      await _play(tester, 1.2);
      expect(_state(tester).loaded, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap loads a disc at once and the ticker sleeps',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const DiscTrayPickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_at(tester, DiscTrayPickerState.slot(3)));
      await tester.pump();
      await _play(tester, .5);
      expect(_state(tester).loaded, 3);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
