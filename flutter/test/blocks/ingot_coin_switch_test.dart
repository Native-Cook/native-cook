import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/ingot_coin_switch/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/ingot_coin_switch/ingot_coin_switch.dart';
import 'package:native_cook_free_flutter/blocks/pickers/ingot_coin_switch/motion.dart';

import '../support/port_support.dart';

typedef _M = IngotCoinSwitchMotion;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// The rows of the Stocks / Commodities switch on the test phone (top inset 62).
Uint8List _switch(Uint8List rgba) =>
    Uint8List.sublistView(rgba, 393 * 4 * 655, 393 * 4 * 710);

String? _mode(WidgetTester tester) => tester
    .getSemantics(find.bySemanticsLabel(RegExp('^Explore')))
    .getSemanticsData()
    .value;

void main() {
  test('the loop morphs to coins after 2.4 s and back after 6.4 s', () {
    final f = IngotFrame();
    _M.autoFrame(2, f);
    expect(f.m.every((m) => m == 0), isTrue);
    _M.autoFrame(5, f);
    expect(f.m.every((m) => m > .99), isTrue);
    expect(f.sel, closeTo(1, .01));
    _M.autoFrame(9.9, f);
    expect(f.m.every((m) => m.abs() < 1e-9), isTrue);
    expect(_M.frontIndex(f), isA<int>());
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => IngotCoinSwitch(previewTime: t),
      loop: IngotCoinSwitch.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo taps Stocks at 2.4 s', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const IngotCoinSwitchDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 1);
    final turned = await framePixels(tester);
    expect(turned, isNot(equals(first))); // the ring turns
    expect(_switch(turned), equals(_switch(first)));
    await _frames(tester, 1.6);
    expect(_switch(await framePixels(tester)), isNot(equals(_switch(first))));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on Stocks switches; 2 s later the ring goes home', (
    tester,
  ) async {
    await preparePort(tester);
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(portView(const IngotCoinSwitchDemo()));
    await tester.pump();
    await _frames(tester, .5);
    await tester.tapAt(const Offset(196.5 - 80, 62 + 620));
    await tester.pump();
    expect(_mode(tester), 'Stocks');
    // A drag spins the ring and lets it coast.
    final gesture = await tester.startGesture(const Offset(150, 450));
    for (var i = 1; i <= 6; i++) {
      await gesture.moveBy(
        const Offset(20, 0),
        timeStamp: Duration(milliseconds: 16 * i),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up(timeStamp: const Duration(milliseconds: 112));
    await _frames(tester, 1.5);
    expect(_mode(tester), 'Stocks');
    await _frames(tester, 1);
    expect(_mode(tester), 'Commodities');
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the ring still', (tester) async {
    await preparePort(tester);
    await pumpAt(tester, (t) => IngotCoinSwitch(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(
      portView(const IngotCoinSwitchDemo(), reduced: true),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
