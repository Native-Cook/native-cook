import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/tassel_gift_certificate/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/tassel_gift_certificate/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/tassel_gift_certificate/tassel_gift_certificate.dart';

import '../support/port_support.dart';

// The test phone's safe area is 393 × 756, so the 393 × 760 design is scaled by 756 / 760.
const _s = 756 / 760;
Offset _screen(Offset design) =>
    Offset(196.5 + (design.dx - 196.5) * _s, 62 + design.dy * _s);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TasselGiftCertificateState _state(WidgetTester tester) => tester
    .state<TasselGiftCertificateState>(find.byType(TasselGiftCertificate));

void main() {
  test('the loop fans the tassel and lets it fall again', () {
    expect(TasselGiftCertificateMotion.pose(0), 0);
    expect(TasselGiftCertificateMotion.pose(4), 1);
    expect(TasselGiftCertificateMotion.pose(7), 0);
    expect(TasselGiftCertificateMotion.released(.8, 1), .8);
    expect(TasselGiftCertificateMotion.released(.8, 2.45), 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TasselGiftCertificate(previewTime: t),
      loop: TasselGiftCertificate.loop,
      between: [2, 4, 6],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo starts fanning within two seconds', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const TasselGiftCertificateDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 2);
    expect(_state(tester).pose, greaterThan(.1)); // the fan began at 1.4 s
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging sideways fans the tassel, the button saves it, then the loop returns',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const TasselGiftCertificateDemo()));
      await tester.pump();
      final state = _state(tester);
      final gesture = await tester.startGesture(
        _screen(const Offset(196, 400)),
      );
      await tester.pump(const Duration(milliseconds: 50));
      for (var i = 0; i < 5; i++) {
        await gesture.moveBy(const Offset(18, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.pose, closeTo(90 / _s / (180 * _s), .02));
      await gesture.up();
      await _frames(tester, 1);
      expect(state.pose, greaterThan(.45)); // held after release

      await tester.tapAt(_screen(TasselGiftCertificateLayout.button.center));
      await tester.pump();
      expect(state.activated, isTrue);
      expect(state.pose, 1);
      await _frames(tester, 2.6); // hold 2 s, settle .45 s, the loop restarts
      expect(state.pose, closeTo(0, 1e-9));
      await _frames(tester, 1);
      expect(state.pose, 0); // t = 1 s: before the loop's fan
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the fanned rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const TasselGiftCertificateDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).pose, TasselGiftCertificateMotion.reducedPose);
    await tester.pumpWidget(const SizedBox());
  });
}
