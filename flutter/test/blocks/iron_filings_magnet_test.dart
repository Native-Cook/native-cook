import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/iron_filings_magnet/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/iron_filings_magnet/iron_filings_magnet.dart';

import '../support/port_support.dart';

const _loop = IronFilingsMagnet.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

IronFilingsMagnetState _state(WidgetTester tester) =>
    tester.state(find.byType(IronFilingsMagnet));

Future<void> _prepare(WidgetTester tester) =>
    preparePort(tester, loadResources: IronFilingsMagnetResources.load);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await _prepare(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => IronFilingsMagnet(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => IronFilingsMagnet(previewTime: t),
      loop: _loop,
      between: [2.5, 4.5, 6.8],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts the figure eight', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const IronFilingsMagnetDemo()));
    await tester.pump();
    final engine = _state(tester).engine!;
    final home = engine.mag[0];
    final angle = engine.ang[450];
    await _frames(tester, 2);
    expect((engine.mag[0] - home).abs(), greaterThan(5));
    expect(engine.ang[450], isNot(closeTo(angle, 1e-6)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag moves magnet A and a tap flips it', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const IronFilingsMagnet(autoPlay: false)));
    await tester.pump();
    final engine = _state(tester).engine!;
    expect(tester.hasRunningAnimations, isFalse);
    final start = Offset(engine.mag[0], engine.mag[1]);
    final gesture = await tester.startGesture(start);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(start + Offset(-6.0 * i, 4.0 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _frames(tester, .6);
    expect(engine.mag[0], closeTo(start.dx - 60, 3));
    expect(engine.mag[1], closeTo(start.dy + 40, 3));
    await gesture.up();
    await _frames(tester, 1);
    await tester.tapAt(Offset(engine.mag[0], engine.mag[1]));
    await _frames(tester, 1);
    expect(engine.mag[2], closeTo(math.pi, .02));
    await _frames(tester, 3);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(
      portView(const IronFilingsMagnetDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await pumpAt(tester, (t) => IronFilingsMagnet(previewTime: t), 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
