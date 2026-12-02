import 'dart:math' as math;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/spirograph_draw/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/spirograph_draw/motion.dart';
import 'package:native_cook_free_flutter/blocks/playground/spirograph_draw/spirograph_draw.dart';

import '../support/port_support.dart';

const _loop = SpirographDrawModel.loop;

SpirographDrawState _state(WidgetTester tester) =>
    tester.state(find.byType(SpirographDraw));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: SpirographDrawResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SpirographDraw(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts rolling and drawing', (tester) async {
    await preparePort(tester, loadResources: SpirographDrawResources.load);
    await tester.pumpWidget(portView(const SpirographDrawDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final e = _state(tester).engine;
    expect(e.clock, closeTo(2, .05));
    expect(e.phi, greaterThan(.1));
    expect(e.ink.isEmpty, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap moves the pen to the next hole, a drag rolls the gear', (
    tester,
  ) async {
    await preparePort(tester, loadResources: SpirographDrawResources.load);
    await tester.pumpWidget(portView(const SpirographDrawDemo()));
    await tester.pump();
    await _frames(tester, 6);
    final s = _state(tester);
    final e = s.engine;
    final c = s.layout!.center;
    await tester.tapAt(c + const Offset(0, -40));
    await _frames(tester, 40);
    expect(e.holeTarget, 3);
    expect(e.hole, closeTo(3, .01));
    expect(e.hold, greaterThan(3));
    expect(find.text('40-tooth gear · hole 4 · 12 loops'), findsOneWidget);

    final phi0 = e.phi;
    final g = await tester.startGesture(c + const Offset(120, 0));
    await _frames(tester, 1);
    for (var i = 1; i <= 12; i++) {
      final a = i * .1;
      await g.moveTo(
        c + Offset(120 * _cos(a), 120 * _sin(a)),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await _frames(tester, 1);
    }
    expect(e.dragging, isTrue);
    expect(e.phi - phi0, closeTo(1.1, .02));
    await g.up(timeStamp: const Duration(milliseconds: 16 * 13));
    await _frames(tester, 3);
    expect(e.omega, greaterThan(0));
    expect(e.ink.isEmpty, isFalse);

    // The gear buttons switch the gear.
    await tester.tap(find.text('72'));
    await _frames(tester, 40);
    expect(e.gear, 3);
    expect(find.text('72-tooth gear · hole 4 · 4 loops'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the clean sheet', (tester) async {
    await preparePort(tester, loadResources: SpirographDrawResources.load);
    await tester.pumpWidget(
      portView(const SpirographDrawDemo(), reduced: true),
    );
    await tester.pump();
    await _frames(tester, 3);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.ink.isEmpty, isTrue);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}

double _cos(double a) => math.cos(a);
double _sin(double a) => math.sin(a);
