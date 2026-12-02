import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/glyph_reflow_edit/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/glyph_reflow_edit/glyph_reflow_edit.dart';
import 'package:native_cook_free_flutter/blocks/text/glyph_reflow_edit/motion.dart';

import '../support/port_support.dart';

const _loop = GlyphReflowEditMotion.loop;

GlyphReflowEditState _state(WidgetTester tester) =>
    tester.state(find.byType(GlyphReflowEdit));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('pairs shared letters and keeps the stats of the other stacks', () {
    final pairs = GlyphReflowEditMatch.glyphs('the cat sat', 'a cat sat down');
    expect(pairs, contains((4, 2))); // "cat" is an anchor
    expect(
      GlyphReflowEditLayout.stats(
        GlyphReflowEdit.originalText,
        GlyphReflowEdit.defaultVersions[0].text,
      ),
      ('24', '7 s', '−47%'),
    );
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlyphReflowEdit(previewTime: t),
      loop: _loop,
      // At 4.5 s the text is back on the original and the ghost between beats.
      between: [_loop / 4, 3.4, 5, _loop * 3 / 4],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo morphs to Shorter', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlyphReflowEditDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final f = _state(tester).frame;
    expect(f.clock, closeTo(2, .02));
    expect(f.progress, greaterThan(.6));
    expect(f.auto, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chip rewrites, and 2 s later it springs back and loops', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlyphReflowEditDemo()));
    await tester.pump();
    await _frames(tester, 20);
    final s = _state(tester);
    final warmer = s.geo(const Size(393, 852)).chip(1).center;
    await tester.tapAt(warmer);
    await _frames(tester, 60);
    expect(s.frame.auto, isFalse);
    expect(s.frame.tone, 1);
    expect(s.frame.progress, closeTo(1, .02));
    await _frames(tester, 200);
    expect(s.frame.auto, isTrue);
    expect(s.frame.tone, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging the bar scrubs the rewrite', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlyphReflowEditDemo()));
    await tester.pump();
    final s = _state(tester);
    final g = s.geo(const Size(393, 852));
    final gesture = await tester.startGesture(Offset(g.trackLeft, g.trackY));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveTo(Offset(g.trackLeft + g.trackWidth * .7, g.trackY));
    await tester.pump(const Duration(milliseconds: 16));
    expect(s.frame.held, isTrue);
    expect(s.frame.progress, closeTo(.7, .01));
    await gesture.up();
    await _frames(tester, 60);
    expect(s.frame.progress, closeTo(1, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first rewrite', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GlyphReflowEditDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).frame.progress, 1);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
