import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/owl_alarm_ruler/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/owl_alarm_ruler/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/owl_alarm_ruler/owl_alarm_ruler.dart';

import '../support/port_support.dart';

typedef _M = OwlMotion;

OwlAlarmRulerState _state(WidgetTester tester) =>
    tester.state<OwlAlarmRulerState>(find.byType(OwlAlarmRuler));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _at(double t) => ColoredBox(
  color: const Color(0xFFEDEDED),
  child: OwlAlarmRuler(previewTime: t),
);

const _ruler = Offset(200, 600);
const _cta = Offset(200, 765);

void main() {
  test('the film drags three times, crosses noon and presses the button', () {
    final f = OwlFrame();
    _M.frameAt(0, f);
    expect(_M.timeLabel(f.pos), '1:05 PM');
    expect(f.press, 0);
    _M.frameAt(2.4, f);
    expect(_M.jsRound(f.pos), greaterThan(0));
    _M.frameAt(5.0, f);
    expect(_M.meridiem(f.pos), 1); // the morning side
    expect(f.flip.abs(), greaterThan(90));
    _M.frameAt(8.0, f);
    expect(f.press, greaterThan(.5));
    _M.frameAt(8.5, f);
    expect(f.startle, greaterThan(0));
    _M.frameAt(9.99, f);
    expect(f.pos, 0);
    expect(f.flip.abs(), lessThan(1e-3));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: OwlAlarmRulerResources.load);
    await expectLoopCloses(tester, widgetAt: _at, loop: OwlAlarmRuler.loop);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a drag moves the ruler, the button startles the owl, 2 s later it loops again',
    (tester) async {
      await preparePort(tester, loadResources: OwlAlarmRulerResources.load);
      await tester.pumpWidget(portView(const OwlAlarmRulerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(
        tester,
        2,
      ); // the first beat: the ruler is dragged six ticks later
      var s = _state(tester);
      expect(s.engine.mode, _M.auto);
      expect(s.frame.pos, greaterThan(3));
      expect(s.label, isNot('1:05 PM'));
      expect(await framePixels(tester), isNot(equals(first)));

      // Drag the ruler left by about five ticks: it takes over and lands on a whole tick.
      final g = await tester.startGesture(_ruler);
      await tester.pump();
      expect(s.engine.mode, _M.live);
      final from = s.frame.pos;
      for (var i = 1; i <= 10; i++) {
        await g.moveBy(
          const Offset(-6, 0),
          timeStamp: Duration(milliseconds: 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(s.engine.dragging, isTrue);
      await g.up(timeStamp: const Duration(milliseconds: 600));
      await _play(tester, 1.3);
      s = _state(tester);
      expect(s.frame.pos, closeTo(s.frame.pos.roundToDouble(), 1e-6));
      expect(s.frame.pos, greaterThan(from + 3));

      // The button: pressed, then the owl jumps.
      final b = await tester.startGesture(_cta);
      await _play(tester, .1);
      expect(s.frame.press, greaterThan(.5));
      await b.up();
      await _play(tester, .3);
      expect(s.frame.startle, greaterThan(0));

      // Quiet: the startle ends, 2 s pass, it eases home and the film starts over.
      await _play(tester, 4);
      expect(s.engine.mode, _M.auto);
      expect(s.label, '1:05 PM');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no film; a drag moves the ruler and the ticker sleeps again',
    (tester) async {
      await preparePort(tester, loadResources: OwlAlarmRulerResources.load);
      await tester.pumpWidget(
        portView(const OwlAlarmRulerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final g = await tester.startGesture(_ruler);
      await tester.pump();
      for (var i = 1; i <= 8; i++) {
        await g.moveBy(
          const Offset(-6, 0),
          timeStamp: Duration(milliseconds: 30 * i),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      await g.up(timeStamp: const Duration(milliseconds: 900));
      await _play(tester, 1.5);
      final s = _state(tester);
      expect(s.label, isNot('1:05 PM'));
      expect(s.frame.startle, -1);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
