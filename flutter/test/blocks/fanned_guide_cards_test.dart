import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/fanned_guide_cards/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/fanned_guide_cards/fanned_guide_cards.dart';
import 'package:native_cook_free_flutter/blocks/cards/fanned_guide_cards/motion.dart';

import '../support/port_support.dart';

// On the test phone the fan's centre is (196.5, 440): the front card, the left and right cards.
const _front = Offset(196.5, 446);
const _left = Offset(90, 420);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

String? _hint(String place) =>
    find.semantics.byLabel(RegExp('^$place,')).evaluate().single.hint;

void main() {
  test(
    'the loop taps every card to the front and ends with the fan as it began',
    () {
      final deck = FannedGuideCardsDeck.at(0);
      expect([for (var i = 0; i < 3; i++) deck.slotOf(i)], [0, 1, 2]);
      expect(FannedGuideCardsDeck.at(2).slotOf(2), 1);
      expect(FannedGuideCardsDeck.at(4).slotOf(0), 1);
      expect(fannedSpringStep(1.4), 1);
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FannedGuideCardsResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FannedGuideCardsDemoProbe(t),
      loop: FannedGuideCards.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo deals the fan and brings the right card to the front',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester, loadResources: FannedGuideCardsResources.load);
      await tester.pumpWidget(portView(const FannedGuideCardsDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      expect(_hint('Cappadocia'), 'In front');
      await _frames(tester, 2);
      expect(tester.takeException(), isNull);
      expect(_hint('Taj Mahal'), 'In front');
      expect(await framePixels(tester), isNot(equals(first)));
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a tap brings a side card forward, a drag sends the front card aside',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester, loadResources: FannedGuideCardsResources.load);
      final selected = <int>[];
      final booked = <int>[];
      await tester.pumpWidget(
        portView(
          SafeArea(
            child: Center(
              child: SizedBox(
                height: 520,
                child: FannedGuideCards(
                  onSelect: selected.add,
                  onBook: booked.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await _frames(
        tester,
        2.2,
      ); // dealt, and the loop's first swap brought the Taj Mahal forward
      await tester.tapAt(_left);
      await _frames(tester, 1.5);
      expect(selected, [0]);
      expect(_hint('Great Pyramid'), 'In front');

      final gesture = await tester.startGesture(_front);
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(15, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester, 1.5);
      expect(selected.length, 2);
      expect(
        _hint(['Great Pyramid', 'Cappadocia', 'Taj Mahal'][selected[1]]),
        'In front',
      );

      await tester.tapAt(
        _front + const Offset(0, 118),
      ); // the pill of the front card
      await _frames(tester, .3);
      expect(booked, [selected[1]]);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the fan; a tap still swaps', (tester) async {
    final semantics = tester.ensureSemantics();
    await preparePort(tester, loadResources: FannedGuideCardsResources.load);
    await tester.pumpWidget(
      portView(const FannedGuideCardsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_left);
    await _frames(tester, .2);
    expect(_hint('Great Pyramid'), 'In front');
    await _frames(tester, 3.5);
    expect(tester.hasRunningAnimations, isFalse);
    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
  });
}

/// The demo's layout with the loop frozen at [t].
class FannedGuideCardsDemoProbe extends StatelessWidget {
  const FannedGuideCardsDemoProbe(this.t, {super.key});
  final double t;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFF0F2EF),
    child: SafeArea(
      child: Center(
        child: SizedBox(
          height: 520,
          width: double.infinity,
          child: FannedGuideCards(previewTime: t),
        ),
      ),
    ),
  );
}
