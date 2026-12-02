import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/wind_chime_tones/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/wind_chime_tones/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/wind_chime_tones/wind_chime_tones.dart';

import '../support/port_support.dart';

typedef _M = WindChimeTonesMotion;

WindChimeTonesClock _clock(WidgetTester tester) =>
    (tester.state(find.byType(WindChimeTones)) as dynamic).clock
        as WindChimeTonesClock;

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo full screen on the port phone (393 x 852, insets 62 / 34).
final _l = WindChimeTonesLayout(393, 852, 62, 34);
final _playButton = Offset(203 * _l.sx, _l.y(776));
final _powerButton = Offset(317 * _l.sx, _l.y(292));

void main() {
  test('the film presses play, the chimes kick the cards, then pauses', () {
    final f = WindChimeTonesFrame();
    _M.frameAt(0, f);
    expect([f.playing, f.music, f.finger], [false, -1, 0]);
    _M.frameAt(2.0, f);
    expect(f.playing, isTrue);
    final pose = WindChimeTonesPose();
    f.ride(_l.toolBody(0), false, pose);
    expect(pose.y.abs() + pose.x.abs(), greaterThan(.1));
    expect(f.kick, isNot(0));
    _M.frameAt(8.7, f);
    expect(f.playing, isFalse);
    final end = _M.pinned(9.99);
    expect(end.kick, 0);
    expect(end.glow, lessThan(.001));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: WindChimeTonesResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => WindChimeTones(previewTime: t),
      loop: WindChimeTones.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; power switches it off and on, play and pause take over, then it loops',
    (tester) async {
      await preparePort(tester, loadResources: WindChimeTonesResources.load);
      await tester.pumpWidget(portView(const WindChimeTonesDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final c = _clock(tester);
      await _play(tester, 2); // play pressed at 0.7, the first chimes rang
      expect(c.frame.playing, isTrue);
      expect(c.frame.glow, greaterThan(.01));
      expect(await framePixels(tester), isNot(equals(first)));

      await tester.tapAt(_powerButton);
      await _play(tester, .6);
      expect(c.isOn, isFalse);
      expect(c.frame.power, 0);
      expect(c.frame.playing, isFalse);
      await tester.tapAt(_playButton); // ignored while off
      await tester.pump();
      expect(c.frame.playing, isFalse);

      await tester.tapAt(_powerButton);
      await _play(tester, .5);
      await tester.tapAt(_playButton);
      await tester.pump();
      expect(c.frame.playing, isTrue);
      await _play(tester, 1);
      await tester.tapAt(_playButton);
      await tester.pump();
      expect(c.frame.playing, isFalse);

      // Paused, the rings run out, and 2 s after the last touch the loop restarts.
      await _play(tester, 3);
      expect(c.manual, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, the page rests; play plays and the cards stay still',
    (tester) async {
      await preparePort(tester, loadResources: WindChimeTonesResources.load);
      await tester.pumpWidget(
        portView(const WindChimeTonesDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final c = _clock(tester);
      await tester.tapAt(_playButton);
      await _play(tester, 1);
      expect(c.frame.playing, isTrue);
      final pose = WindChimeTonesPose()..x = 1;
      c.frame.ride(_l.toolBody(0), true, pose);
      expect(pose.x, 0);
      await tester.tapAt(_playButton);
      await _play(tester, 4);
      expect(c.frame.playing, isFalse);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
