import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/dollhouse_floors/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/dollhouse_floors/dollhouse_floors.dart';
import 'package:native_cook_free_flutter/blocks/details/dollhouse_floors/motion.dart';

import '../support/port_support.dart';

typedef _M = DollhouseFloorsMotion;

// The middle of the model on the test phone (393 x 852, insets 62 / 34).
const _model = Offset(196.5, 420);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

bool _selected(WidgetTester tester, String label) =>
    tester
        .getSemantics(find.bySemanticsLabel(label))
        .flagsCollection
        .isSelected
        .toBoolOrNull() ??
    false;

void main() {
  test('the script opens the house, visits two floors and stacks it again', () {
    final f = DollhouseFloorsFrame();
    _M.script(.5, f);
    expect((f.e, f.sel), (0, -1));
    _M.script(3, f);
    expect((f.e, f.sel), (1, 0));
    _M.script(4.5, f);
    expect((f.e, f.sel), (1, 1));
    _M.script(8, f);
    expect((f.e, f.sel), (0, -1));
    expect(_M.lifts(1, true), (0, 0));
    expect(_M.lifts(1, false).$2, closeTo(2.6, 1e-9));
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DollhouseFloors(previewTime: t),
      loop: DollhouseFloors.loop,
      between: [1.6, 3, 4.5, 6.8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pulls its floors apart within two seconds', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await preparePort(tester);
    await tester.pumpWidget(portView(const DollhouseFloorsDemo()));
    await tester.pump();
    expect(find.bySemanticsLabel('Pull the floors apart'), findsOneWidget);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(find.bySemanticsLabel('Stack the floors'), findsOneWidget);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag up opens the floors, a chip focuses one, a drag down stacks them',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester);
      await tester.pumpWidget(portView(const DollhouseFloors()));
      await tester.pump();
      final gesture = await tester.startGesture(_model);
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, -20));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester, 1.2);
      expect(find.bySemanticsLabel('Stack the floors'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('First floor'));
      await _frames(tester, .5);
      expect(_selected(tester, 'First floor'), isTrue);
      expect(find.text('First floor · 54 m²'), findsOneWidget);
      await tester.tapAt(_model + const Offset(0, 60));
      await _frames(tester, .3);
      expect(_selected(tester, 'First floor'), isFalse);
      await tester.flingFrom(_model, const Offset(0, 160), 1200);
      await _frames(tester, 1.5);
      expect(find.bySemanticsLabel('Pull the floors apart'), findsOneWidget);
      await _frames(tester, 2);
      expect(tester.hasRunningAnimations, isFalse);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds a still house; opening fades the roof instead of lifting',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const DollhouseFloorsDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tap(find.bySemanticsLabel('Pull the floors apart'));
      await _frames(tester, 2.5);
      expect(find.bySemanticsLabel('Stack the floors'), findsOneWidget);
      expect(await framePixels(tester), isNot(equals(rest)));
      expect(tester.hasRunningAnimations, isFalse);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
