import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/rewards/frost_heart_rewards/demo.dart';
import 'package:native_cook_free_flutter/blocks/rewards/frost_heart_rewards/frost_heart_rewards.dart';
import 'package:native_cook_free_flutter/blocks/rewards/frost_heart_rewards/motion.dart';

import '../support/port_support.dart';

const _loop = FrostHeartRewardsMotion.loop;

Future<void> _fonts() async {
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final l = FontLoader('FrostHeartRewardsInter$w')
      ..addFont(
        rootBundle.load(
          'lib/blocks/rewards/frost_heart_rewards/assets/Inter-$w.ttf',
        ),
      );
    await l.load();
  }
}

Future<void> _prepare(WidgetTester tester) async {
  await tester.runAsync(_fonts);
  await preparePort(tester, loadResources: FrostHeartRewardsResources.load);
}

FrostHeartScene _scene(WidgetTester tester) =>
    ((tester.state(find.byType(FrostHeartRewards)) as dynamic).driver
            as FrostHeartRewardsDriver)
        .scene;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await _prepare(tester);
    for (final t in [0.0, 1.0, 2.3, 3.2, 4.6, 7.6, _loop]) {
      await pumpAt(tester, (t) => FrostHeartRewards(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FrostHeartRewards(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo claims 25 and 50 UPs', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const FrostHeartRewardsDemo()));
    await tester.pump();
    expect(_scene(tester).balance, 1650);
    await _frames(tester, 2);
    expect(_scene(tester).balance, closeTo(1725, .01));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chip tap claims it; the screen returns to rest', (
    tester,
  ) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const FrostHeartRewards()));
    await tester.pump();
    // The "10" chip (design 147.5, 528.8 at 393 / 402).
    const k = 393 / 402;
    await tester.tapAt(const Offset(147.5 * k, 528.8 * k));
    await tester.pump();
    await _frames(tester, 1);
    expect(_scene(tester).balance, closeTo(1660, .01));
    // A tap on the bear bounces it.
    await tester.tapAt(const Offset(175 * k, 180 * k));
    await _frames(tester, 4);
    expect(_scene(tester).balance, 1650);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(
      portView(const FrostHeartRewardsDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
