import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/flight_status_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/flight_status_card/flight_status_card.dart';
import 'package:native_cook_free_flutter/blocks/cards/flight_status_card/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

FlightStatusCardState _state(WidgetTester tester) =>
    tester.state(find.byType(FlightStatusCard));

void main() {
  test(
    'the flight takes off, lands, rewinds and is back at the gate by the loop',
    () {
      expect(FscModel.at(.5).progress, 0);
      expect(FscModel.at(3).status, 1);
      final landed = FscModel.at(6);
      expect(landed.status, 2);
      expect(landed.green, 1);
      final end = FscModel.at(8.99);
      expect(end.progress, 0);
      expect(end.status, 0);
      expect(end.green, 0);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FlightStatusCardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: FlightStatusCard(previewTime: t)),
      loop: FlightStatusCard.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo takes off within two seconds', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FlightStatusCardResources.load);
    await tester.pumpWidget(portView(const FlightStatusCardDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(tester.hasRunningAnimations, isTrue);
    final m = _state(tester).model;
    expect(m.progress, greaterThan(.04));
    expect(m.status, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging the badge scrubs to the landing, then the loop rewinds',
    (tester) async {
      final semantics = tester.ensureSemantics();
      var landed = 0;
      await preparePort(tester, loadResources: FlightStatusCardResources.load);
      await tester.pumpWidget(
        portView(
          Center(
            child: FlightStatusCard(autoPlay: true, onLand: () => landed++),
          ),
        ),
      );
      await tester.pump();
      final origin = tester.getTopLeft(find.byType(FlightStatusCard));
      final badge =
          origin +
          const Offset(
            8 + FscMetrics.lineX + FscMetrics.badge,
            FscMetrics.panelY + FscMetrics.lineY,
          );
      final g = await tester.startGesture(badge);
      for (var i = 1; i <= 12; i++) {
        await g.moveBy(const Offset(10, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_state(tester).model.status, 2);
      expect(landed, 1);
      await g.up();
      await _frames(tester, .5);
      expect(_state(tester).model.green, 1);
      expect(find.semantics.byValue(RegExp('Landed, Arrived')), findsOneWidget);
      await _frames(tester, 2.4);
      expect(_state(tester).model.progress, 0);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the gate', (tester) async {
    await preparePort(tester, loadResources: FlightStatusCardResources.load);
    await tester.pumpWidget(
      portView(const FlightStatusCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
