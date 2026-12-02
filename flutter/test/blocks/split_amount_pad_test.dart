import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/split_amount_pad/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/split_amount_pad/split_amount_pad.dart';

import '../support/port_support.dart';

SplitAmountPadState _state(WidgetTester tester) =>
    tester.state(find.byType(SplitAmountPad));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: SplitAmountPadResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SplitAmountPad(previewTime: t),
      loop: SplitAmountPad.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types its first digits', (tester) async {
    await preparePort(tester, loadResources: SplitAmountPadResources.load);
    await tester.pumpWidget(portView(const SplitAmountPadDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final m = _state(tester).model;
    expect(m.playing, isTrue);
    expect(m.typed, [1, 2, 8, 10]);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a key press takes over; a friend tap leaves the split', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SplitAmountPadResources.load);
    await tester.pumpWidget(portView(const SplitAmountPadDemo()));
    await tester.pump();
    await _frames(tester, 10);
    final state = _state(tester);
    final l = state.layout!;
    // the "7" key: third row, first column
    final seven = Offset(
      20 + l.keyW / 2,
      l.padY + 2 * (l.keyH + l.gap) + l.keyH / 2,
    );
    await tester.tapAt(seven);
    await _frames(tester, 20);
    expect(state.model.playing, isFalse);
    expect(state.model.typed, [7]);
    // Ines, the fourth friend
    await tester.tapAt(Offset(20 + 3.5 * l.column, l.seatsY + l.disc / 2));
    await _frames(tester, 20);
    expect(state.model.active, [1, 1, 1, 0]);
    // 2 s after the last touch the pad clears and the loop comes back
    await _frames(tester, 60 * 3 + 30);
    expect(state.model.playing, isTrue);
    expect(state.model.active, [1, 1, 1, 1]);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the finished amount', (tester) async {
    await preparePort(tester, loadResources: SplitAmountPadResources.load);
    await tester.pumpWidget(
      portView(const SplitAmountPadDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).model.typed, [1, 2, 8, 10, 4, 0]);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
