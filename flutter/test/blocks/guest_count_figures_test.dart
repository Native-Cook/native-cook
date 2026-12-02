import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/guest_count_figures/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/guest_count_figures/guest_count_figures.dart';
import 'package:native_cook_free_flutter/blocks/pickers/guest_count_figures/motion.dart';

import '../support/port_support.dart';

GuestCountFiguresViewState _state(WidgetTester tester) =>
    tester.state(find.byType(GuestCountFigures));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

const _g = GuestCountFiguresGeo(top: 62);

void main() {
  test(
    'the script adds an adult, two children, takes them away and rests on one adult',
    () {
      final f = GuestCountFiguresFrame();
      for (final (t, figures, m) in const [
        (0.0, 1, 0.0),
        (2.0, 2, 0.0),
        (5.6, 4, 1.0),
        (9.95, 1, 0.0),
      ]) {
        GuestCountFiguresMotion.scriptFrame(t, 196.5, f);
        expect(f.count, figures, reason: 't = $t');
        expect(f.m, closeTo(m, .01), reason: 't = $t');
      }
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GuestCountFigures(previewTime: t),
      loop: GuestCountFigures.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a tap on − takes over, 3.6 s later the loop restarts',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const GuestCountFiguresDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: a second adult hopped in
      expect(_state(tester).frame.count, 2);
      expect(_state(tester).state, const GuestCountFiguresState(2, 0, false));
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(Offset(_g.cx - 120, _g.numY));
      await tester.pump();
      expect(_state(tester).sim.live, isTrue);
      expect(_state(tester).state, const GuestCountFiguresState(1, 0, false));
      await _play(tester, 1);
      expect(_state(tester).frame.count, 1);
      // Scrub the big numeral two steps to the right: three adults.
      final g = await tester.startGesture(Offset(_g.cx, _g.numY));
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await g.moveBy(const Offset(9, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      expect(_state(tester).state.adults, 3);
      await _play(tester, 3.5);
      expect(_state(tester).sim.live, isTrue);
      await _play(tester, .2);
      expect(_state(tester).sim.live, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: two adults and two children hold still; a tap still changes the count',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const GuestCountFiguresDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      expect(_state(tester).frame.count, 4);
      await tester.tapAt(Offset(_g.rowMinusX, _g.rowC));
      await tester.pump();
      expect(_state(tester).state, const GuestCountFiguresState(2, 1, true));
      await tester.pump(const Duration(milliseconds: 50));
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pump(const Duration(seconds: 4));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
