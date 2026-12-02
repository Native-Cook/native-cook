import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/stamped_ticket_pile/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/stamped_ticket_pile/stamped_ticket_pile.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Future<StampedTicketPileState> _open(
  WidgetTester tester, {
  bool reduced = false,
  bool autoPlay = true,
}) async {
  await preparePort(tester);
  await tester.pumpWidget(
    portView(
      autoPlay
          ? const StampedTicketPileDemo()
          : const StampedTicketPile(autoPlay: false),
      reduced: reduced,
    ),
  );
  await tester.pump();
  return tester.state<StampedTicketPileState>(find.byType(StampedTicketPile));
}

void main() {
  testWidgets('paints the loop and ends where it began', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => StampedTicketPile(previewTime: t),
      loop: StampedTicketPile.loop,
      between: const [1, 2.5, 4.5, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo shuffles the top ticket away', (
    tester,
  ) async {
    final state = await _open(tester);
    expect(state.front, 0);
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(state.sim.shuffles, 2);
    expect(state.front, 2);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without autoPlay the pile is dealt, then a tap shuffles it', (
    tester,
  ) async {
    final state = await _open(tester, autoPlay: false);
    await _frames(tester, 3.4);
    expect(state.sim.stampAt.every((s) => s > 0 && s < state.sim.time), isTrue);
    expect(state.front, 0);
    await tester.tapAt(const Offset(196.5, 426));
    await _frames(tester, 1.2);
    expect(state.front, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the pile; a tap fades the next ticket in', (
    tester,
  ) async {
    final state = await _open(tester, reduced: true);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(const Offset(196.5, 426));
    await _frames(tester, .5);
    expect(state.front, 1);
    await tester.pumpWidget(const SizedBox());
  });
}
