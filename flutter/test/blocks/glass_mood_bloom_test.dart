import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glass_mood_bloom/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glass_mood_bloom/glass_mood_bloom.dart';
import 'package:native_cook_free_flutter/blocks/pickers/glass_mood_bloom/motion.dart';

import '../support/port_support.dart';

GlassMoodBloomState _state(WidgetTester tester) =>
    tester.state<GlassMoodBloomState>(find.byType(GlassMoodBloom));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => GlassMoodBloom(previewTime: t);

Offset _at(WidgetTester tester, Offset p) =>
    tester.getTopLeft(find.byType(GlassMoodBloom)) + p;

void main() {
  test(
    'the loop walks up to Very Pleasant, down to Very Unpleasant and back to Neutral',
    () {
      for (final (t, mood) in const [
        (.5, 3),
        (2.0, 4),
        (4.0, 6),
        (6.2, 2),
        (8.0, 0),
        (9.8, 3),
      ]) {
        expect(GmbModel.bucket(GmbModel.loopValue(t)), mood, reason: 't = $t');
      }
      expect(GmbModel.loopValue(10), GmbModel.loopValue(0));
      final look = GmbLook();
      GmbModel.look(0, look);
      expect(
        GmbModel.radius(.3, look),
        closeTo(1, 1e-9),
      ); // Neutral is a circle
      GmbModel.look(-1, look);
      expect(GmbModel.valley(look), lessThan(.8)); // Very Unpleasant is a star
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(tester, widgetAt: _stage, loop: GlassMoodBloom.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; the slider and the flower choose a mood, 2.9 s after a release it loops',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(portView(const GlassMoodBloomDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: Slightly Pleasant
      expect(_state(tester).mood, 4);
      expect(await framePixels(tester), isNot(equals(first)));

      final lay = _state(tester).layout;
      var g = await tester.startGesture(
        _at(tester, Offset(lay.knobX1, lay.sliderY)),
      );
      await _play(tester, .5);
      expect(_state(tester).touching, isTrue);
      expect(_state(tester).mood, 6);
      await g.moveBy(Offset(-(lay.knobX1 - lay.knobX0) * .15, 0));
      await _play(tester, .4);
      await g.up();
      await _play(tester, 1);
      expect(_state(tester).mood, 5); // sprung to Pleasant
      expect(_state(tester).frame.v, closeTo(2 / 3, .01));

      // Across the flower: 160 pt to the left is half the range.
      g = await tester.startGesture(_at(tester, Offset(lay.cx, lay.cy)));
      for (var i = 0; i < 16; i++) {
        await g.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _play(tester, 1);
      expect(_state(tester).mood, 2); // Slightly Unpleasant
      await _play(tester, 2.2);
      expect(
        _state(tester).frame.v.abs(),
        lessThan(.01),
      ); // back at Neutral, the loop restarting
      await _play(tester, 1.6);
      expect(_state(tester).mood, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: Neutral rests, a tap on the slider sets the mood at once',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const GlassMoodBloomDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      expect(_state(tester).mood, 3);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final lay = _state(tester).layout;
      await tester.tapAt(_at(tester, Offset(lay.knobX0, lay.sliderY)));
      await tester.pump();
      expect(_state(tester).mood, 0);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
