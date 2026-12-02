import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/coin_pile_collect/art.dart';
import 'package:native_cook_free_flutter/blocks/rewards/coin_pile_collect/coin_pile_collect.dart';
import 'package:native_cook_free_flutter/blocks/rewards/coin_pile_collect/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/coin_pile_collect/driver.dart';
import 'package:native_cook_free_flutter/blocks/rewards/coin_pile_collect/motion.dart';

import '../support/port_support.dart';

typedef _M = CoinPileCollectMotion;
const _loop = _M.LOOP;

CoinPileCollectDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(CoinPileCollect)) as dynamic).driver
        as CoinPileCollectDriver;

/// The amount the hopper shows, in cents.
double _shown(CoinPileCollectDriver d) => d.a[1024 + 12];

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: CoinPileCollectResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => CoinPileCollect(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => CoinPileCollect(previewTime: t),
      loop: _loop,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pours the first coins', (tester) async {
    await preparePort(tester, loadResources: CoinPileCollectResources.load);
    await tester.pumpWidget(portView(const CoinPileCollectDemo()));
    await tester.pump();
    final d = _driver(tester);
    final full = _shown(d);
    expect(full, closeTo(22034, 1));
    await _frames(tester, 2);
    // The scripted finger holds Collect from 0.5 s: coins drain into it and the amount counts down.
    expect(_M.clockOf(d.a), closeTo(2, .05));
    expect(_shown(d), lessThan(full - 100));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('holding Collect pours the pile into the button', (tester) async {
    await preparePort(tester, loadResources: CoinPileCollectResources.load);
    await tester.pumpWidget(portView(const CoinPileCollect(autoPlay: false)));
    await tester.pump();
    final d = _driver(tester);
    final full = _shown(d);
    final g = (tester.state(find.byType(CoinPileCollect)) as dynamic).geometry;
    final pill = Offset(g.ox + (204 + 99) * g.s, g.oy + (250 + 298) * g.s);
    final gesture = await tester.startGesture(pill);
    await _frames(tester, 2.5);
    expect(d.fingerDown, 1);
    expect(_shown(d), lessThan(full - 100));
    await gesture.up();
    await _frames(tester, .5);
    expect(d.fingerDown, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the full pile', (tester) async {
    await preparePort(tester, loadResources: CoinPileCollectResources.load);
    await tester.pumpWidget(
      portView(const CoinPileCollectDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_shown(_driver(tester)), closeTo(22034, 1));
    await tester.pumpWidget(const SizedBox());
  });
}
