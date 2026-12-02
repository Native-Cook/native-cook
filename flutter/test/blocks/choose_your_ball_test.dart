import 'dart:math' as math;

import 'package:flutter/widgets.dart' show ValueKey;
import 'package:flutter_test/flutter_test.dart';

import 'package:native_cook_free_flutter/blocks/pickers/choose_your_ball/choose_your_ball.dart';
import 'package:native_cook_free_flutter/blocks/pickers/choose_your_ball/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/choose_your_ball/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/choose_your_ball/shells.dart';

import '../support/port_support.dart';

void main() {
  ChooseYourBallMotion controller({int initialSlot = 0}) =>
      ChooseYourBallMotion(slotCount: 26, initialSlot: initialSlot);

  void finish(ChooseYourBallMotion motion) {
    for (var frame = 0; motion.moving && frame < 180; frame++) {
      motion.advance(1 / 60);
    }
    expect(motion.moving, isFalse);
  }

  // The first snap sample comes from running ChooseYourBallSpring.step in Swift.
  test(
    'horizontal lock starts from recognition and turns one revolution per slot',
    () {
      final motion = controller();
      motion.begin(Offset.zero);
      motion.move(const Offset(-10, 0));
      expect(motion.axis, BallDragAxis.undecided);
      motion.move(const Offset(-11, 0));
      expect(motion.axis, BallDragAxis.turn);
      expect(motion.offset, 0);
      motion.move(const Offset(-75, 152));
      expect(motion.offset, .5);
      expect(motion.selectedSlot, 1);
      expect(motion.yaw, closeTo(-math.pi, 1e-12));
      expect(motion.release(velocityX: -1200), isFalse);
      motion.advance(1 / 60);
      expect(motion.offset, closeTo(.5081647312921211, 1e-10));
      finish(motion);
      expect(motion.offset, 1);
    },
  );

  test('fling clamps to one slot, cancellation lands on the nearest slot', () {
    final motion = controller();
    motion.begin(Offset.zero);
    motion.move(const Offset(11, 0));
    motion.move(const Offset(400, 0));
    expect(motion.offset, inInclusiveRange(-1.166667, -1));
    motion.release(velocityX: 10000);
    finish(motion);
    expect(motion.offset, -1);
    expect(motion.selectedSlot, 25);

    motion.begin(Offset.zero);
    motion.move(const Offset(-11, 0));
    motion.move(const Offset(-142, 0));
    motion.release(cancelled: true);
    finish(motion);
    expect(motion.offset, 0);
  });

  test('vertical look holds selection and returns the camera home', () {
    final motion = controller(initialSlot: 7);
    motion.begin(Offset.zero);
    motion.move(const Offset(0, 11));
    motion.move(const Offset(0, 201));
    expect(motion.axis, BallDragAxis.look);
    expect(motion.tilt, 1);
    expect(
      motion.cameraPosition.y,
      closeTo(math.sin(25 * math.pi / 180) * 5.9, 1e-12),
    );
    expect(motion.selectedSlot, 7);
    motion.release();
    finish(motion);
    expect(motion.tilt, 0);
    expect(motion.cameraPosition, (x: 0.0, y: 0.0, z: 5.9));
  });

  test(
    'thumb selection takes the shortest path, including negative halves',
    () {
      final motion = controller();
      motion.selectSlot(25);
      finish(motion);
      expect(motion.offset, -1);
      motion.begin(Offset.zero);
      motion.move(const Offset(-11, 0));
      motion.move(const Offset(-75, 0));
      expect(motion.offset, -.5);
      expect(motion.selectedSlot, 0);
    },
  );

  test('reduced motion disables tilt and snaps instantly', () {
    final motion = controller()..reduceMotion = true;
    motion.selectSlot(25);
    expect(motion.selectedSlot, 25);
    expect(motion.moving, isFalse);
    motion.begin(Offset.zero);
    motion.move(const Offset(0, 201));
    expect(motion.tilt, 0);
    expect(motion.cameraPosition.z, 5.9);
  });

  test(
    'touch interrupt pauses the current turn and cross-axis failure persists',
    () {
      final motion = controller();
      motion.selectSlot(2);
      motion.advance(1 / 60);
      final offset = motion.offset;
      motion.begin(Offset.zero);
      motion.move(const Offset(0, 35));
      expect(motion.axis, BallDragAxis.look);
      motion.move(const Offset(220, 35));
      expect(motion.axis, BallDragAxis.look);
      expect(motion.offset, offset);
      expect(motion.moving, isFalse);
    },
  );

  testWidgets(
    'the manual gallery demo opens on a shaded shell and rests until touched',
    (tester) async {
      await preparePort(
        tester,
        loadResources: ChooseYourBall.preload,
        systemFonts: true,
      );
      await tester.pumpWidget(portView(const ChooseYourBallDemo()));
      final first = await framePixels(tester);
      expect(first.toSet().length, greaterThan(60));
      expect(find.bySemanticsLabel('Equip VESPER'), findsOneWidget);
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(await framePixels(tester), equals(first));
    },
  );

  testWidgets('all 26 finishes paint distinguishable hero pixels', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: ChooseYourBall.preload,
      systemFonts: true,
    );
    final fingerprints = <String>{};
    for (var index = 0; index < ballShells.length; index++) {
      await tester.pumpWidget(
        portView(ChooseYourBall(key: ValueKey(index), initialSlot: index)),
      );
      final pixels = await framePixels(tester);
      final fingerprint = <int>[];
      for (var y = 334; y <= 472; y += 23) {
        for (var x = 130; x <= 268; x += 23) {
          final offset = (y * 393 + x) * 4;
          fingerprint.addAll(pixels.sublist(offset, offset + 3));
        }
      }
      fingerprints.add(fingerprint.join(','));
      expect(tester.takeException(), isNull, reason: ballShells[index].name);
    }
    expect(fingerprints.length, 26);
  });

  testWidgets(
    'a swipe drives the shell into the next slot, and Equip reports it',
    (tester) async {
      await preparePort(
        tester,
        loadResources: ChooseYourBall.preload,
        systemFonts: true,
      );
      final equipped = <int>[];
      await tester.pumpWidget(portView(ChooseYourBall(onEquip: equipped.add)));
      final first = await framePixels(tester);
      final gesture = await tester.startGesture(const Offset(196, 410));
      await gesture.moveBy(const Offset(-15, 0));
      await gesture.moveBy(const Offset(-76, 0));
      await tester.pump();
      expect(find.bySemanticsLabel('Equip BASALT'), findsOneWidget);
      expect(await framePixels(tester), isNot(equals(first)));
      await gesture.up();
      await tester.pump();
      for (var frame = 0; frame < 45; frame++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      await tester.tapAt(const Offset(196, 734));
      expect(equipped, [1]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tilt changes the painted shell and springs back to the same frame',
    (tester) async {
      await preparePort(
        tester,
        loadResources: ChooseYourBall.preload,
        systemFonts: true,
      );
      await tester.pumpWidget(portView(const ChooseYourBallDemo()));
      final first = await framePixels(tester);
      final gesture = await tester.startGesture(const Offset(180, 390));
      await gesture.moveBy(const Offset(0, -16));
      await gesture.moveBy(const Offset(0, -125));
      await tester.pump();
      expect(await framePixels(tester), isNot(equals(first)));
      await gesture.up();
      await tester.pump();
      for (var i = 0; i < 75; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(await framePixels(tester), equals(first));
    },
  );

  testWidgets(
    'reduce motion keeps camera level and thumbnail selection is immediate',
    (tester) async {
      await preparePort(
        tester,
        loadResources: ChooseYourBall.preload,
        systemFonts: true,
      );
      await tester.pumpWidget(
        portView(const ChooseYourBallDemo(), reduced: true),
      );
      final first = await framePixels(tester);
      await tester.dragFrom(const Offset(180, 390), const Offset(0, -150));
      await tester.pump();
      expect(await framePixels(tester), equals(first));
      await tester.tapAt(const Offset(237, 794));
      await tester.pump();
      expect(find.bySemanticsLabel('Equip BASALT'), findsOneWidget);
      final selected = await framePixels(tester);
      await tester.pump(const Duration(milliseconds: 900));
      expect(await framePixels(tester), equals(selected));
    },
  );

  testWidgets('Equip unpresses after a held finger drags away', (tester) async {
    await preparePort(
      tester,
      loadResources: ChooseYourBall.preload,
      systemFonts: true,
    );
    await tester.pumpWidget(portView(const ChooseYourBallDemo()));
    final idle = await framePixels(tester);
    final finger = await tester.startGesture(const Offset(196, 734));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(await framePixels(tester), isNot(equals(idle)));
    await finger.moveBy(const Offset(0, -75));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(await framePixels(tester), equals(idle));
    await finger.cancel();
  });

  testWidgets(
    'visible thumbnail accessibility targets follow fractional motion',
    (tester) async {
      await preparePort(tester, loadResources: ChooseYourBall.preload);
      await tester.pumpWidget(portView(const ChooseYourBallDemo()));
      const origin = Offset(196, 410);
      final finger = await tester.startGesture(origin);
      await finger.moveBy(const Offset(-15, 0));
      await finger.moveBy(const Offset(-38.4, 0));
      await tester.pump();
      expect(find.bySemanticsLabel('GLAZE'), findsOneWidget);
      expect(
        tester.getCenter(find.bySemanticsLabel('BASALT')).dx,
        closeTo(224.5, .1),
      );
      await finger.cancel();
    },
  );
}
