import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/departure_board_ticket/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/departure_board_ticket/departure_board_ticket.dart';
import 'package:native_cook_free_flutter/blocks/cards/departure_board_ticket/motion.dart';

import '../support/port_support.dart';

typedef _M = DepartureBoardTicketMotion;

// The ticket on the test phone (393 x 852, insets 62 / 34): left 32.5, top 153.
const _top = Offset(196.5, 153 + 200);
const _stub = Offset(196.5, 153 + 520);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

/// Share of bytes that differ visibly: a live frame against a preview of the same moment.
double _difference(Uint8List a, Uint8List b) {
  var n = 0;
  for (var i = 0; i < a.length; i++) {
    if ((a[i] - b[i]).abs() > 8) n++;
  }
  return n / a.length;
}

void main() {
  test('the script flaps the board, tears the stub off and lets it go', () {
    expect(_M.scriptPull(2.4), 0);
    expect(_M.scriptPull(3.6), _M.pullMax);
    expect(_M.stubAt(0, 3.6), greaterThan(_M.drop));
    expect(_M.stubAt(2, 3.6), closeTo(_M.tilt, .2));
    expect(_M.stubAt(0, 6.99).abs(), lessThan(1e-3));
    expect(_M.flapGlyph(72, 0, 3), isNot(_M.glyphs[7])); // H mid-flap
    expect(_M.flapGlyph(72, 0, 8), _M.glyphs[7]);
    expect(_M.flapText('22:10', 2, 6), isNot('22:10'));
    expect(_M.flapText('22:10', 2, 12), '22:10');
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DepartureBoardTicket(previewTime: t),
      loop: DepartureBoardTicket.loop,
      between: [1, 1.75, 3.5, 5.25],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo flaps its board at 0.8 s as the script says',
    (tester) async {
      await preparePort(tester);
      await pumpAt(tester, (t) => DepartureBoardTicket(previewTime: t), 1.3);
      final flapping = await framePixels(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(portView(const DepartureBoardTicketDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _frames(tester, 1.3);
      expect(tester.takeException(), isNull);
      final live = await framePixels(tester);
      expect(_difference(live, first), greaterThan(.01));
      expect(_difference(live, flapping), lessThan(.002));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a tap flaps the board; pulling the stub tears it off and it snaps back',
    (tester) async {
      await preparePort(tester);
      var presses = 0, tears = 0;
      await tester.pumpWidget(
        portView(
          DepartureBoardTicket(
            autoPlay: false,
            onPress: () => presses++,
            onTear: () => tears++,
          ),
        ),
      );
      await tester.pump();
      await _frames(tester, 2);
      await tester.tapAt(_top);
      await tester.pump();
      expect(presses, 1);

      final gesture = await tester.startGesture(_stub);
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(tears, 1);
      await _frames(tester, .5);
      await gesture.up();
      await _frames(tester, 1.5);
      expect(tester.takeException(), isNull);
      expect(tears, 1);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion holds a still ticket; the stub follows the finger at once',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const DepartureBoardTicketDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      final gesture = await tester.startGesture(_stub);
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      expect(await framePixels(tester), isNot(equals(rest)));
      await gesture.up();
      await tester.pump();
      expect(await framePixels(tester), equals(rest));
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
