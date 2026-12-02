import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/tangram_snap/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/tangram_snap/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/tangram_snap/tangram_snap.dart';

import '../support/port_support.dart';

const _loop = TangramSnapModel.loop;

TangramSnapState _state(WidgetTester tester) =>
    tester.state(find.byType(TangramSnap));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: TangramSnapResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TangramSnap(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sets its first piece', (tester) async {
    await preparePort(tester, loadResources: TangramSnapResources.load);
    await tester.pumpWidget(portView(const TangramSnapDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final e = _state(tester).engine;
    expect(e.clock, closeTo(2, .05));
    expect(e.placedCount, greaterThanOrEqualTo(1));
    expect(e.pieces.slot[0], 0);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap turns a piece, a drag carries one', (tester) async {
    await preparePort(tester, loadResources: TangramSnapResources.load);
    await tester.pumpWidget(portView(const TangramSnapDemo()));
    await tester.pump();
    await _frames(tester, 6);
    final e = _state(tester).engine;
    final p = e.pieces;
    // The square (3) rests in the well.
    final before = p.ta[3];
    await tester.tapAt(Offset(p.x[3], p.y[3]));
    await _frames(tester, 30);
    expect(p.ta[3], closeTo(before + math.pi / 4, 1e-9));
    expect(e.hold, greaterThan(4));

    final x0 = p.x[6], y0 = p.y[6];
    final g = await tester.startGesture(Offset(x0, y0));
    await _frames(tester, 2);
    for (var i = 0; i < 6; i++) {
      await g.moveBy(
        const Offset(-10, -6),
        timeStamp: Duration(milliseconds: 100 + 16 * i),
      );
      await _frames(tester, 1);
    }
    await _frames(tester, 20);
    expect(e.held, 6);
    expect(p.x[6], closeTo(x0 - 60, 2));
    expect(p.lift[6], greaterThan(.8));
    await g.up(timeStamp: const Duration(milliseconds: 600));
    await _frames(tester, 60);
    expect(e.held, -1);
    expect(p.lift[6], lessThan(.05));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the empty cat', (tester) async {
    await preparePort(tester, loadResources: TangramSnapResources.load);
    await tester.pumpWidget(portView(const TangramSnapDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.placedCount, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
