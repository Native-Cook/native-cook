import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/liquid_folder_year/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/liquid_folder_year/liquid_folder_year.dart';

import '../support/port_support.dart';

void main() {
  const loop = LiquidFolderYear.loop;

  testWidgets('liquid folder year: shader loads', (tester) async {
    await tester.runAsync(LiquidFolderResources.load);
    expect(LiquidFolderResources.ready, isTrue);
  });

  testWidgets('liquid folder year: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LiquidFolderResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => LiquidFolderYear(previewTime: t),
      loop: loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'liquid folder year: the untouched demo plays, a tap plays on to the year',
    (tester) async {
      await preparePort(tester, loadResources: LiquidFolderResources.load);
      await tester.pumpWidget(portView(const LiquidFolderYearDemo()));
      await tester.pump();
      final state = tester.state<LiquidFolderYearState>(
        find.byType(LiquidFolderYear),
      );
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(state.time, greaterThan(1.9), reason: 'the rim light has run');
      expect(tester.takeException(), isNull);

      // A tap plays on from where the film was to the year, then holds it.
      await tester.tapAt(const Offset(196, 420));
      await tester.pump();
      expect(state.touching, isFalse);
      await tester.pump(const Duration(milliseconds: 1500));
      expect(state.time, 4.8);
      expect(state.recovery, 1);
      // 2 s after the release the material settles, then the film restarts.
      await tester.pump(const Duration(milliseconds: 800));
      expect(state.recovery, lessThan(1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(state.recovery, 1);
      expect(state.time, lessThan(.5));

      // A drag across half the screen moves the film by 2.6 s.
      final g = await tester.startGesture(const Offset(100, 500));
      await tester.pump();
      final origin = state.time;
      await g.moveBy(const Offset(196.5, 0));
      await tester.pump();
      expect(state.time, closeTo(origin + 2.6, 1e-6));
      await g.up();
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('liquid folder year: reduced motion holds the year', (
    tester,
  ) async {
    await preparePort(tester, loadResources: LiquidFolderResources.load);
    await tester.pumpWidget(
      portView(const LiquidFolderYearDemo(), reduced: true),
    );
    await tester.pump();
    final state = tester.state<LiquidFolderYearState>(
      find.byType(LiquidFolderYear),
    );
    expect(state.time, 4.8);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
