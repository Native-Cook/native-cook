import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/camera_mode_arc_dial/camera_mode_arc_dial.dart';
import 'package:native_cook_free_flutter/blocks/pickers/camera_mode_arc_dial/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/camera_mode_arc_dial/motion.dart';

import '../support/port_support.dart';

typedef _Model = CameraModeArcDialModel;
typedef _K = CameraModeArcDialMetrics;

_Model _model(WidgetTester tester) =>
    (tester.state(find.byType(CameraModeArcDial)) as dynamic).model as _Model;

_Model _film(double t) => _Model.filmAt(t, count: 10, initial: 2);

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// The demo's dial on the port screen: 336 x 304, centred on a 360 pt stage under the 62 pt status bar.
const _origin = Offset((393 - 336) / 2, 62 + (852 - 62 - 34 - 360) / 2 + 28);

/// Where the ring's mark sits [degrees] clockwise of the index.
Offset _onRing(double degrees) {
  final a = degrees * math.pi / 180;
  return _origin +
      Offset(
        _K.centerX + _K.ring * math.sin(a),
        _K.centerY - _K.ring * math.cos(a),
      );
}

void main() {
  test(
    'the film rests on AUTO, clicks to C3 with one pause after M and sweeps back',
    () {
      expect(_film(0).caption, 2);
      expect(_film(1.3).caption, 3);
      expect(_film(2).caption, 4);
      expect(_film(3.6).caption, 6);
      expect(_film(4.2).caption, 7);
      expect(_film(5.6).caption, 9);
      final end = _film(7.9);
      expect(end.caption, 2);
      expect(end.turn.value(end.now), 2);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ColoredBox(
        color: const Color(0xFF000000),
        child: Center(child: CameraModeArcDial(previewTime: t)),
      ),
      loop: CameraModeArcDial.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays by itself; a tap brings a mark under the index, a drag turns the ring, then it loops',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const CameraModeArcDialDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      final m = _model(tester);
      await _play(tester, 2); // the first beats: clicks to P and S
      expect(m.playing, isTrue);
      expect(m.caption, 4);
      expect(await framePixels(tester), isNot(equals(first)));

      // A tap on the next mark clockwise clicks it in.
      await tester.tapAt(_onRing(_K.step));
      expect(m.playing, isFalse);
      await _play(tester, .6);
      expect(m.selected, 5);
      expect(m.caption, 5);

      // A slow drag two marks anticlockwise round the centre turns the ring on by two.
      final g = await tester.startGesture(_onRing(0));
      for (var i = 1; i <= 19; i++) {
        await g.moveTo(
          _onRing(-2.0 * i),
          timeStamp: Duration(milliseconds: 16 * i),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump(const Duration(milliseconds: 200));
      await g.up(timeStamp: const Duration(milliseconds: 600));
      await _play(tester, .8);
      expect(m.selected, 7);
      expect(m.turn.value(m.now), closeTo(7, .01));

      // Quiet for 2 s: it sweeps back to AUTO and the loop starts again.
      await _play(tester, 2.2);
      expect(m.playing, isTrue);
      expect(m.caption, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: the rest frame holds; a tap jumps the ring and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const CameraModeArcDialDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final m = _model(tester);
      await tester.tapAt(_onRing(-_K.step));
      await tester.pump();
      expect(m.selected, 1);
      expect(m.caption, 1);
      await _play(tester, .5);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
