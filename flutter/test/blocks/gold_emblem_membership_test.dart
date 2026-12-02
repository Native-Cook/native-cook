import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/gold_emblem_membership/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/gold_emblem_membership/gold_emblem_membership.dart';
import 'package:native_cook_free_flutter/blocks/cards/gold_emblem_membership/motion.dart';

import '../support/port_support.dart';

const _loop = GoldEmblemMembershipMotion.loop;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(GoldEmblemMembership));
GoldEmblemMembershipDriver _driver(WidgetTester tester) =>
    _state(tester).driver as GoldEmblemMembershipDriver;
GoldEmblemMembershipLayout _layout(WidgetTester tester) =>
    _state(tester).layout as GoldEmblemMembershipLayout;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(
      tester,
      loadResources: GoldEmblemMembershipResources.load,
    );
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GoldEmblemMembership(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GoldEmblemMembership(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo swipes and melts the gold card', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: GoldEmblemMembershipResources.load,
    );
    await tester.pumpWidget(portView(const GoldEmblemMembershipDemo()));
    await tester.pump();
    final f = _driver(tester).frame;
    expect(f.cast, 0);
    await _frames(tester, 36); // 0.6 s: the finger is down, the card is pulled
    expect(f.finger, greaterThan(.5));
    expect(f.drag, lessThan(0));
    await _frames(tester, 84); // 2 s: the plate is melting into platinum
    expect(f.from, 0);
    expect(f.to, 1);
    expect(f.cast, greaterThan(.6));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe casts the next tier, then the loop resumes', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: GoldEmblemMembershipResources.load,
    );
    await tester.pumpWidget(portView(const GoldEmblemMembershipDemo()));
    await tester.pump();
    final d = _driver(tester), l = _layout(tester);
    final c = Offset(l.cardX + l.cardW / 2, l.cardY + l.cardH / 2);
    final g = await tester.startGesture(c);
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(-15, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(d.frame.drag, lessThan(-10));
    await g.up();
    await _frames(tester, 6);
    expect(d.frame.to, 1);
    await _frames(tester, 100);
    expect(d.frame.shown, 1);
    expect(d.frame.cast, 0);
    expect(d.frame.drag.abs(), lessThan(1));
    expect(find.bySemanticsLabel(RegExp('Platinum member')), findsOneWidget);
    await _frames(tester, 180); // back to gold, then the loop
    expect(d.frame.shown, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds still and switches tiers at once', (
    tester,
  ) async {
    await preparePort(
      tester,
      loadResources: GoldEmblemMembershipResources.load,
    );
    await tester.pumpWidget(
      portView(const GoldEmblemMembershipDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
