import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/desk_fan_speed/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/desk_fan_speed/desk_fan_speed.dart';
import 'package:native_cook_free_flutter/blocks/pickers/desk_fan_speed/motion.dart';

import '../support/port_support.dart';

typedef _M = DfsMotion;

DeskFanSpeedState _state(WidgetTester tester) =>
    tester.state(find.byType(DeskFanSpeed));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Future<void> _prepare(WidgetTester tester) => preparePort(
  tester,
  loadResources: () async {
    await DeskFanSpeed.load();
    // textures decode for real
    await Future<void>.delayed(const Duration(milliseconds: 300));
  },
);

void main() {
  test(
    'the film: 20 whole turns, levels 1-2-3-1-Off, the head home at both ends',
    () {
      expect(_M.filmTurns(_M.loop), closeTo(20, 1e-9));
      expect(_M.filmTurns(0), 0);
      expect(
        [
          for (final t in [.5, 1.0, 3.0, 5.0, 7.0, 8.0]) _M.filmLevel(t),
        ],
        [0, 1, 2, 3, 1, 0],
      );
      expect(_M.filmSpeed(_M.loop), closeTo(0, 1e-9));
      expect(_M.filmYaw(_M.loop), closeTo(_M.yawRest, 1e-9));
      expect(_M.rpmAt(_M.speeds[3]), 1480);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await _prepare(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DeskFanSpeed(previewTime: t),
      loop: _M.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap on 3 spins it up, a drag aims the head, 2 s later the film returns',
    (tester) async {
      await _prepare(tester);
      await tester.pumpWidget(portView(const DeskFanSpeedDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: level 1 at 0.8 s
      final s = _state(tester);
      expect(s.frame.level, 1);
      expect(s.frame.pose.speed, greaterThan(1));
      expect(await framePixels(tester), isNot(equals(first)));

      // tap the control's "3"
      final l = DfsLayout(portScreen, portInsets);
      await tester.tapAt(
        Offset(l.picker.left + l.cell * 3.5, l.picker.center.dy),
      );
      await _play(tester, 1.5);
      expect(s.frame.filming, isFalse);
      expect(s.frame.level, 3);
      expect(s.frame.pose.speed, greaterThan(3.5));

      // a sideways drag on the fan turns the head
      final yaw = s.frame.pose.yaw;
      final g = await tester.startGesture(const Offset(200, 300));
      for (var i = 1; i <= 10; i++) {
        await g.moveTo(Offset(200 + i * 12.0, 302));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await _play(tester, .5);
      expect(s.frame.pose.yaw, greaterThan(yaw + 15));

      // 2 s idle + 1.3 s home: the film starts over
      await _play(tester, 4);
      expect(s.frame.filming, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion: a still at level 2', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const DeskFanSpeedDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).frame.level, 2);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
