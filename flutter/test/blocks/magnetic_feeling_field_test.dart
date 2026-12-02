import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/magnetic_feeling_field/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/magnetic_feeling_field/magnetic_feeling_field.dart';
import 'package:native_cook_free_flutter/blocks/pickers/magnetic_feeling_field/motion.dart';

import '../support/port_support.dart';

typedef _M = MagneticFeelingFieldMotion;
typedef _L = MagneticFeelingFieldLabelTransition;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(MagneticFeelingField));

String _word(List<MagneticFeelingFieldGlyph> glyphs) =>
    glyphs.map((g) => g.character).join();

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('the route leaves the centre, visits each mood and comes home', () {
    expect(_M.scriptX(0), .5);
    expect(_M.scriptX(_M.loop), .5);
    expect(_M.scriptY(_M.loop), .5);
    expect(_M.mood(_M.scriptX(1.85)), 1);
    expect(_M.mood(_M.scriptX(3.4)), 2);
    final out = [
      for (var i = 0; i < 6; i++) MagneticFeelingFieldGlyph('', 0, 0),
    ];
    _L.loopPose(0, out);
    expect(_word(out), 'Serene');
    _L.loopPose(1.8, out);
    expect(_word(out), 'Wonder');
    _L.loopPose(3.4, out);
    expect(_word(out), 'Tender');
    _L.loopPose(7.99, out);
    expect(_word(out), 'Serene');
    expect(_L.returnCrossing(.5), isNull);
    expect(_L.returnCrossing(.9), inInclusiveRange(0, 1));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MagneticFeelingField(previewTime: t),
      loop: MagneticFeelingField.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets(
    'plays; a drag takes the field and the word, then it eases home; the button toggles',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const MagneticFeelingFieldDemo()));
      await tester.pump();
      await _frames(tester, 2);
      // The first beat: the route has swept right, into Wonder.
      final s = _state(tester);
      expect(s.focusX as double, greaterThan(.7));
      expect(_word(s.glyphs as List<MagneticFeelingFieldGlyph>), 'Wonder');
      expect(
        find.bySemanticsLabel('This dream left me feeling Wonder'),
        findsOneWidget,
      );

      // Drag to the field's left edge: Tender.
      final g = await tester.startGesture(
        const Offset(24.5 + 24 + 296 * .5, 467 + 23.5 + 208 * .5),
      );
      await tester.pump();
      for (var i = 1; i <= 6; i++) {
        await g.moveBy(
          const Offset(-296 * .5 / 6, 0),
          timeStamp: Duration(milliseconds: 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(s.held as bool, isTrue);
      expect(s.focusX as double, closeTo(0, .01));
      await _frames(tester, .5);
      expect(_word(s.glyphs as List<MagneticFeelingFieldGlyph>), 'Tender');
      expect(s.activity as double, 1);
      await g.up();
      await _frames(tester, 1.5);
      expect(s.focusX as double, closeTo(0, .01));
      await _frames(tester, 1.3);
      expect(s.touched, isNull);
      expect(_word(s.glyphs as List<MagneticFeelingFieldGlyph>), 'Serene');

      await tester.tapAt(const Offset(196.5, 796));
      await tester.pump();
      expect(s.saved as bool, isTrue);
      await _frames(tester, 3);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const MagneticFeelingFieldDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
