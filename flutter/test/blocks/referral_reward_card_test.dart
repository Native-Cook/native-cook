import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/referral_reward_card/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/referral_reward_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/referral_reward_card/model.dart';
import 'package:native_cook_free_flutter/blocks/cards/referral_reward_card/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/referral_reward_card/referral_reward_card.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

RrModel _model(WidgetTester tester) =>
    (tester.state(find.byType(ReferralRewardCard)) as dynamic).model as RrModel;

void main() {
  test(
    'the autoplay invites five friends, unlocks three rewards and starts over every 14.8 s',
    () {
      final m = RrModel(haptics: false)
        ..configure(RrLayout(360))
        ..start(0, autoPlay: true);
      final counts = <int>[];
      var last = m.count;
      for (var f = 0; f < 60 * 31; f++) {
        m.tick(f * 1000 / 60);
        if (m.count != last) counts.add(last = m.count);
      }
      expect(counts, [3, 4, 5, 6, 7, 2, 3, 4, 5, 6, 7, 2]);
      expect(m.level.value, 0);
      expect(RrMath.tier(7), 3);
      expect(RrMath.arc(4), .5);
    },
  );

  testWidgets('paints every quarter of the cycle and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ReferralRewardResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ReferralRewardCard(previewTime: t),
      loop: ReferralRewardCard.loop,
      between: [2.2, 5, 8.6, 11.8],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo arrives and sends its first comet', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ReferralRewardResources.load);
    await tester.pumpWidget(portView(const ReferralRewardCardDemo()));
    await tester.pump();
    await _frames(tester, .2);
    final first = await framePixels(tester);
    await _frames(tester, 1.8);
    expect(tester.takeException(), isNull);
    expect(_model(tester).count, 3);
    expect(_model(tester).path, isNotNull);
    expect(_model(tester).comet.value, inExclusiveRange(0, 1.2));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a drag moves the row; the button invites the friend in the lens',
    (tester) async {
      await preparePort(tester, loadResources: ReferralRewardResources.load);
      await tester.pumpWidget(
        portView(const ReferralRewardCard(autoPlay: false)),
      );
      await tester.pump();
      await _frames(tester, 1.5);
      final m = _model(tester);
      final l = m.layout;
      final state = tester.state(find.byType(ReferralRewardCard)) as dynamic;
      final card = state.cardAt as Offset;
      expect(m.focus, 2);
      final g = await tester.startGesture(
        card + Offset(l.width / 2 + 60, l.railTop + 112),
      );
      for (var i = 0; i < 14; i++) {
        await g.moveBy(const Offset(-8, 0));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await g.up();
      await _frames(tester, 1.5);
      expect(m.focus, 4);
      expect(m.scroll.value, closeTo(4, 1e-6));

      await tester.tapAt(
        card + Offset(l.width / 2, l.footerTop + l.buttonHeight / 2),
      );
      await _frames(tester, 3);
      expect(m.count, 3);
      expect(m.joined[4], isTrue);
      expect(m.marks[4].value, closeTo(1, 1e-3));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion shows the card still and plays nothing by itself',
    (tester) async {
      await preparePort(tester, loadResources: ReferralRewardResources.load);
      await tester.pumpWidget(
        portView(const ReferralRewardCardDemo(), reduced: true),
      );
      await tester.pump();
      await _frames(tester, .5);
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 4));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      expect(_model(tester).count, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
