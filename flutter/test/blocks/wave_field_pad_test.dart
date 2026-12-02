import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/wave_field_pad/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/wave_field_pad/motion.dart';
import 'package:native_cook_free_flutter/blocks/sliders/wave_field_pad/wave_field_pad.dart';

import '../support/port_support.dart';

typedef _K = WaveFieldPadMetrics;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(WaveFieldPad)) as dynamic;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo on the port screen: scale min(393/402, 806/780, 744/704), the scene at the top.
const _scale = 393 / _K.width;
Offset _pad(double x, double y) =>
    Offset((_K.padX + x) * _scale, (_K.padY + y) * _scale);

void main() {
  test(
    'the film presses, carries to a corner, forms the sand and comes home',
    () {
      final f = WaveFieldPadFrame()..setLoop(0);
      expect([f.u, f.v, f.press, f.settle], [.5, .5, 0, 0]);
      f.setLoop(1.0);
      expect(f.press, 1);
      expect(f.u, greaterThan(.5));
      f.setLoop(3.0);
      expect(f.u, closeTo(.8, 1e-9));
    expect(f.v, closeTo(.78, 1e-9));
      expect(f.settle, 1);
      expect(f.lock, greaterThan(.9));
      f.setLoop(5.72);
      expect(f.u, greaterThan(1)); // flung into the right wall
      f.setLoop(8.95);
      expect([f.u, f.v, f.press], [.5, .5, 0]);
      final end = WaveFieldPadFrame()..setLoop(_K.loop);
      expect(end.beat, closeTo(WaveFieldPadFrame().beat, 1e-9));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: WaveFieldPadResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WaveFieldPad(previewTime: t),
      loop: WaveFieldPad.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a drag takes the puck, a double tap recenters, then it loops again',
    (tester) async {
      await preparePort(tester, loadResources: WaveFieldPadResources.load);
      await tester.pumpWidget(portView(const WaveFieldPadDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final s = _state(tester);
      await _play(
        tester,
        2,
      ); // the first beat: pressed and carried up to the right
      final f = s.frame as WaveFieldPadFrame;
      expect(f.u, greaterThan(.7));
      expect(f.v, greaterThan(.7));
      expect(await framePixels(tester), isNot(equals(first)));

      // A drag from the puck down to the left carries it there.
      final g = await tester.startGesture(_pad(f.localX, f.localY));
      for (var i = 1; i <= 20; i++) {
        await g.moveBy(
          const Offset(-6, 6),
          timeStamp: Duration(milliseconds: 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(s.automatic, isFalse);
      expect((s.live as WaveFieldPadLive).motion, WaveFieldPadMotion.drag);
      await _play(tester, .3);
      await g.up(timeStamp: const Duration(milliseconds: 1000));
      await _play(tester, .8);
      expect(f.u, lessThan(.6));

      // A double tap on the pad springs the puck home.
      await tester.tapAt(_pad(60, 60));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tapAt(_pad(60, 60));
      await _play(tester, 1);
      expect(f.u, closeTo(.5, .02));
      expect(f.v, closeTo(.5, .02));

      // Quiet: the loop takes over again.
      await _play(tester, 3);
      expect(s.automatic, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the sand forms and the picture rests; a drag moves the puck at once',
    (tester) async {
      await preparePort(tester, loadResources: WaveFieldPadResources.load);
      await tester.pumpWidget(
        portView(const WaveFieldPadDemo(), reduced: true),
      );
      await tester.pump();
      await _play(tester, 1);
      expect(tester.hasRunningAnimations, isFalse);
      final rest = await framePixels(tester);
      final s = _state(tester);
      final g = await tester.startGesture(_pad(177, 177));
      await g.moveBy(const Offset(60, -60));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
      final f = s.frame as WaveFieldPadFrame;
      expect(f.u, closeTo(.5 + 60 / _scale / 266, .02));
      await g.up();
      await _play(tester, 1);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
