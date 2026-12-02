import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/spin_morph_icons/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/spin_morph_icons/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/spin_morph_icons/spin_morph_icons.dart';

import '../support/port_support.dart';

SpinMorphIconsState _state(WidgetTester tester) =>
    tester.state(find.byType(SpinMorphIcons));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

void main() {
  test('six steps, each held 0.55 s then morphed', () {
    expect(SpinMotion.indexAt(.5), 0);
    expect(SpinMotion.indexAt(1.2), closeTo(1, 1e-9));
    expect(SpinMotion.indexAt(7.19), closeTo(6, 1e-3));
    expect(
      SpinMotion.profiles.every(
        (p) => p.length == 120 && p.every((r) => r > .3),
      ),
      isTrue,
    );
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SpinMorphIcons(previewTime: t),
      loop: SpinMorphIcons.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays untouched; a drag picks the next icon; 2 s later the loop resumes from it',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const SpinMorphIconsDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the drop has turned into the leaf
      expect(_state(tester).value, greaterThan(1));
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 1.5);
      final before = SpinMotion.rounded(_state(tester).value);

      final g = await tester.startGesture(const Offset(300, 375));
      for (var i = 1; i <= 9; i++) {
        await g.moveBy(const Offset(-10, 0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(_state(tester).touching, isTrue);
      await g.up();
      await _play(tester, .5);
      expect(_state(tester).value, closeTo(before + 1, 1e-9));
      await _play(tester, 2.0);
      expect(_state(tester).manual, isFalse);
      await _play(tester, .6); // the resumed loop holds 0.55 s, then morphs on
      expect(_state(tester).value, greaterThan(before + 1));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the first icon', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const SpinMorphIconsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
