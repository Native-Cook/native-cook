import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/morphing_title_menu/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/morphing_title_menu/morphing_title_menu.dart';
import 'package:native_cook_free_flutter/blocks/text/morphing_title_menu/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/morphing_title_menu/pages.dart';

import '../support/port_support.dart';

const _loop = MorphingTitleMenuMotion.loop;
typedef _K = MorphingTitleMenuMetrics;

MorphingTitleMenuState _state(WidgetTester tester) =>
    tester.state(find.byType(MorphingTitleMenu));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, systemFonts: true);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MorphingTitleMenu(previewTime: t),
      loop: _loop,
      between: const [1.0, 2.0, 3.0, 4.0, 5.0],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo opens its popover, then switches to Faves', (
    tester,
  ) async {
    await preparePort(tester, systemFonts: true);
    await tester.pumpWidget(portView(const MorphingTitleMenuDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 60);
    final state = _state(tester);
    expect(state.clock, closeTo(1, .02));
    expect(state.model.menuOpen, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 60);
    expect(state.model.selected, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'tap the title, pick Favorites; 2 s later the loop returns to Queue',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      final picked = <int>[];
      await tester.pumpWidget(
        portView(MorphingTitleMenu(onSelect: picked.add)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final state = _state(tester);
      final headerY = 62 + _K.headerTop;
      await tester.tapAt(Offset(_K.side + 30, headerY + 27));
      await _frames(tester, 30);
      expect(state.live, isTrue);
      expect(state.model.menuOpen, isTrue);
      await tester.tapAt(
        Offset(
          _K.menuX + 40,
          headerY + _K.titleBox + _K.menuGap + _K.menuInset + 1.5 * _K.menuRow,
        ),
      );
      await _frames(tester, 30);
      expect(state.model.menuOpen, isFalse);
      expect(state.model.selected, 1);
      expect(picked, [1]);
      await _frames(tester, 150); // the 2 s hold, then the return to Queue
      expect(state.model.selected, 0);
      await _frames(tester, 25);
      expect(state.live, isFalse);
      expect(state.clock, lessThan(.5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds the rest frame; a tap still opens the popover',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await tester.pumpWidget(
        portView(const MorphingTitleMenuDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(Offset(_K.side + 30, 62 + _K.headerTop + 27));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_state(tester).model.menuOpen, isTrue);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
