import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/pixel_trophy_unlock/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/pixel_trophy_unlock/motion.dart';
import 'package:native_cook_free_flutter/blocks/rewards/pixel_trophy_unlock/pixel_trophy_unlock.dart';

import '../support/port_support.dart';

const _loop = PixelTrophyUnlockMotion.loop;

PixelTrophyClock _clock(WidgetTester tester) =>
    (tester.state(find.byType(PixelTrophyUnlock)) as dynamic).clock
        as PixelTrophyClock;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

// The second grid tile (Tenfold Triumph) on the 393 x 852 phone.
const _tenfold = Offset(24 + 80 + 25 / 3 + 40, 62 + 444 + 49);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PixelTrophyUnlock(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PixelTrophyUnlock(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo unlocks Tenfold Triumph', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PixelTrophyUnlockDemo()));
    await tester.pump();
    final c = _clock(tester);
    expect(c.channels.colour, 0);
    await _frames(tester, 120);
    expect(c.channels.colour, greaterThan(.9)); // unlocked from 1 s
    expect(c.channels.fly, greaterThan(0)); // the copy takes off
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap unlocks, a second relocks, a locked tile shakes', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const PixelTrophyUnlock(autoPlay: false)));
    await tester.pump();
    final c = _clock(tester);
    await tester.tapAt(_tenfold);
    await _frames(tester, 150);
    expect(c.channels.earned, isTrue);
    expect(find.bySemanticsLabel('Tenfold Triumph, earned'), findsOneWidget);
    await tester.tapAt(_tenfold);
    await _frames(tester, 100);
    expect(c.channels.earned, isFalse);
    expect(c.channels.colour, lessThan(.01));
    await tester.tapAt(_tenfold + const Offset(2 * (80 + 25 / 3), 0));
    await _frames(tester, 3);
    expect(c.shake, 3);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const PixelTrophyUnlockDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
