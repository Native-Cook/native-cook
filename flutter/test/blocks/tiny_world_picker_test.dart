import 'dart:ui' show FragmentProgram;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tiny_world_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tiny_world_picker/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/tiny_world_picker/tiny_world_picker.dart';

import '../support/port_support.dart';

typedef _M = TinyWorldPickerMotion;

TinyWorldPickerClock _clock(WidgetTester tester) =>
    (tester.state(find.byType(TinyWorldPicker)) as dynamic).clock
        as TinyWorldPickerClock;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

// cy = round(852 * .47) on the test phone.
const _cy = 400.0;

void main() {
  testWidgets('the shader loads', (tester) async {
    await tester.runAsync(
      () => FragmentProgram.fromAsset(
        'lib/blocks/pickers/tiny_world_picker/world.frag',
      ),
    );
  });

  test('the script visits the four worlds and closes', () {
    expect(_M.at(0).cur, 0);
    expect(_M.at(2.5).cur, 1);
    expect(_M.at(5).cur, 2);
    expect(_M.at(7).cur, 3);
    final a = _M.at(0), b = _M.at(_M.loop - 1e-9);
    expect(b.m, closeTo(1, 1e-6));
    expect(b.nxt, a.cur);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TinyWorldPickerResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TinyWorldPicker(previewTime: t),
      loop: TinyWorldPicker.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('plays; a drag commits the next world, the script comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TinyWorldPickerResources.load);
    await tester.pumpWidget(portView(const TinyWorldPickerDemo()));
    await tester.pump(); // the ticker's zero
    final c = _clock(tester);
    await _frames(tester, 2);
    // The first beat: Cloud Nest has morphed into Kart Loop.
    expect(c.frame.cur, 1);

    await _frames(tester, 1.2); // past the next morph
    final from = c.frame.cur;
    final g = await tester.startGesture(const Offset(300, _cy));
    await tester.pump();
    for (var i = 1; i <= 10; i++) {
      await g.moveBy(
        const Offset(-13, 0),
        timeStamp: Duration(milliseconds: 40 * i),
      );
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(c.drag, isTrue);
    expect(c.frame.m, greaterThan(.42));
    await g.up(timeStamp: const Duration(milliseconds: 900));
    await _frames(tester, 1);
    expect(c.frame.cur, (from + 1) % 4);
    expect(c.frame.m, 0);
    // 3.5 s after the last touch the script runs again from this world.
    await _frames(tester, 4.5);
    expect(c.frame.cur, isNot((from + 1) % 4));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a dot jumps to its world', (tester) async {
    await preparePort(tester, loadResources: TinyWorldPickerResources.load);
    await tester.pumpWidget(portView(const TinyWorldPicker(autoPlay: false)));
    await tester.pump();
    final c = _clock(tester);
    expect(c.frame.cur, 0);
    await tester.tapAt(const Offset(393 / 2 - 45 + 3 * 30, _cy + 274));
    await tester.pump();
    await _frames(tester, 1.5);
    expect(c.frame.cur, 3);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds', (tester) async {
    await preparePort(tester, loadResources: TinyWorldPickerResources.load);
    await tester.pumpWidget(
      portView(const TinyWorldPickerDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_clock(tester).frame.cur, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
