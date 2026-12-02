import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/liquid_search_morph/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/liquid_search_morph/liquid_search_morph.dart';
import 'package:native_cook_free_flutter/blocks/inputs/liquid_search_morph/motion.dart';

import '../support/port_support.dart';

const _loop = LiquidSearchMorphMetrics.loop;
const _frame = Duration(microseconds: 16667);

LiquidSearchMorphState _state(WidgetTester tester) =>
    tester.state(find.byType(LiquidSearchMorph));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(_frame);
  }
}

void main() {
  testWidgets('the untouched demo opens the search and types by itself', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LiquidSearchMorphResources.load);
    await tester.pumpWidget(portView(const LiquidSearchMorphDemo()));
    await tester.pump();
    await _play(tester, 2);
    final s = _state(tester);
    expect(s.model.opened, isTrue, reason: 'the pill opens at 0.8 s');
    expect(s.model.playing, isTrue);
    expect(s.model.morph.value(s.model.clock), 1);
    await _play(tester, 1);
    expect(s.field.text, 'air');
    expect(s.model.results.length, 5);
    expect(
      s.focus.hasFocus,
      isFalse,
      reason: 'autoplay types without the keyboard',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: LiquidSearchMorphResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LiquidSearchMorph(previewTime: t),
      loop: _loop,
    );
  });

  testWidgets(
    'tapping the pill opens the search, a chip searches, Cancel pours it back',
    (tester) async {
      await preparePort(tester, loadResources: LiquidSearchMorphResources.load);
      final searched = <String>[];
      await tester.pumpWidget(
        portView(LiquidSearchMorph(onSearch: searched.add)),
      );
      await tester.pump();
      final s = _state(tester);
      final l = s.layout!;
      await tester.tapAt(l.closed.center);
      await tester.pump();
      expect(s.model.playing, isFalse, reason: 'a touch takes over');
      await _play(tester, 1);
      expect(s.model.opened, isTrue);
      expect(
        s.focus.hasFocus,
        isTrue,
        reason: 'the keyboard comes up after the morph',
      );
      await tester.tapAt(l.chips[1].center + Offset(0, l.sheetTop));
      await tester.pump();
      expect(s.model.query, 'amber');
      expect(searched, ['amber']);
      await _play(tester, .8);
      expect(s.model.results.length, 1);
      await tester.tapAt(l.cancelRect(1, false).center);
      await _play(tester, .8);
      expect(s.model.opened, isFalse);
      expect(s.model.query, '');
      expect(s.focus.hasFocus, isFalse);
      await _play(tester, 4.1);
      expect(
        s.model.playing,
        isTrue,
        reason: 'the loop starts again 4 s after the search closed',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced motion holds the home page', (tester) async {
    await preparePort(tester, loadResources: LiquidSearchMorphResources.load);
    await tester.pumpWidget(
      portView(const LiquidSearchMorphDemo(), reduced: true),
    );
    await tester.pump();
    final first = await framePixels(tester);
    await _play(tester, 2);
    expect(_state(tester).model.opened, isFalse);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(first));
  });
}
