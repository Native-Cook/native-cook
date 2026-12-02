import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/frost_card_controls/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/frost_card_controls/frost_card_controls.dart';
import 'package:native_cook_free_flutter/blocks/cards/frost_card_controls/motion.dart';

import '../support/port_support.dart';

const _loop = FrostCardControlsMotion.loop;
const _s = 393 / 402;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(FrostCardControls)) as dynamic;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: FrostCardControlsResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => FrostCardControls(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FrostCardControls(previewTime: t),
      loop: _loop,
      between: [2.0, 4.5, 5.9],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses Freeze and ices the card', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FrostCardControlsResources.load);
    await tester.pumpWidget(portView(const FrostCardControlsDemo()));
    await tester.pump();
    final f = _state(tester).frame as FrostCardFrame;
    expect(f.frost, 0);
    await _frames(tester, 2);
    expect(f.frost, greaterThan(.5));
    expect(f.frozenLabel, greaterThan(.9));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on Discard shreds the card and drops a new one', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FrostCardControlsResources.load);
    await tester.pumpWidget(portView(const FrostCardControls(autoPlay: false)));
    await tester.pump();
    final f = _state(tester).frame as FrostCardFrame;
    await tester.tapAt(const Offset((277.5 + 53) * _s, (567.2 + 44.5) * _s));
    await _frames(tester, .5);
    expect(f.shred, inExclusiveRange(0, 1));
    await _frames(tester, 2.5);
    expect(f.shred, -1);
    expect(f.card, 1);
    expect(f.drop, closeTo(1, .02));
    // A tap on the card freezes it from the finger.
    await tester.tapAt(const Offset(100 * _s, 250 * _s));
    await _frames(tester, 1);
    expect(f.frost, greaterThan(.5));
    expect(f.cx, closeTo(100 - 41.5, .5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame; a tap cross-fades the ice', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FrostCardControlsResources.load);
    await tester.pumpWidget(
      portView(const FrostCardControlsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(200, 250 * _s));
    await tester.pump();
    await _frames(tester, .5);
    expect(_state(tester).iced as double, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
