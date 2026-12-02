import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/splash/token_fusion_splash/demo.dart';
import 'package:native_cook_free_flutter/blocks/splash/token_fusion_splash/motion.dart';
import 'package:native_cook_free_flutter/blocks/splash/token_fusion_splash/token_fusion_splash.dart';

import '../support/port_support.dart';

void main() {
  const loop = TokenFusionSplash.loop;
  // The design canvas on the 393 x 852 phone (insets 62 / 34), as Swift's geometry fits it.
  const g = TokenFusionGeometry(393, 852, 62, 34);
  final rest = TokenFusionMotion.sceneAt(0, TokenFusionScene());

  testWidgets('token fusion splash: shader and atlas load', (tester) async {
    await tester.runAsync(TokenFusionResources.load);
    expect(TokenFusionResources.ready, isTrue);
  });

  testWidgets('token fusion splash: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TokenFusionResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TokenFusionSplash(previewTime: t),
      loop: loop,
      between: [loop / 4, loop / 2, loop * 3 / 4],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'token fusion splash: the untouched demo gathers and draws in the first token',
    (tester) async {
      await preparePort(tester, loadResources: TokenFusionResources.load);
      await tester.pumpWidget(portView(const TokenFusionSplashDemo()));
      await tester.pump();
      final state = tester.state<TokenFusionSplashState>(
        find.byType(TokenFusionSplash),
      );
      final first = await framePixels(tester);
      await tester.pump();
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(microseconds: 16667));
      }
      expect(state.time, closeTo(2, .05), reason: 'two seconds of loop ran');
      final c = state.current.coins[0];
      expect(
        TokenFusionMotion.hypot(c.x - 201, c.y - 400),
        lessThan(
          TokenFusionMotion.hypot(
                rest.coins[0].x - 201,
                rest.coins[0].y - 400,
              ) -
              30,
        ),
        reason: 'the first token was drawn toward the core',
      );
      expect(state.current.r, lessThan(rest.r), reason: 'the orb gathered');
      expect(await framePixels(tester), isNot(equals(first)));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'token fusion splash: a token dragged into the core is swallowed, then the loop returns',
    (tester) async {
      await preparePort(tester, loadResources: TokenFusionResources.load);
      final merged = <String>[];
      await tester.pumpWidget(
        portView(TokenFusionSplash(onMerge: (id, _) => merged.add(id))),
      );
      await tester.pump();
      final state = tester.state<TokenFusionSplashState>(
        find.byType(TokenFusionSplash),
      );
      final from = g.screen(rest.coins[1].x, rest.coins[1].y);
      final gesture = await tester.startGesture(from);
      await tester.pump(const Duration(milliseconds: 16));
      expect(state.playing, isFalse, reason: 'the finger took the token');
      final to = g.screen(201, 400);
      for (var i = 1; i <= 20; i++) {
        await gesture.moveTo(Offset.lerp(from, to, i / 20)!);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(merged, ['prism']);
      expect(
        state.current.coins[1].r,
        lessThan(1),
        reason: 'the token is inside the body',
      );
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(
        state.playing,
        isTrue,
        reason: 'the loop came back 2 s after the touch',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'token fusion splash: reduced motion holds the rest frame, a tap merges',
    (tester) async {
      await preparePort(tester, loadResources: TokenFusionResources.load);
      await tester.pumpWidget(
        portView(const TokenFusionSplashDemo(), reduced: true),
      );
      await tester.pump();
      final state = tester.state<TokenFusionSplashState>(
        find.byType(TokenFusionSplash),
      );
      final still = await framePixels(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(still));
      await tester.tapAt(g.screen(rest.coins[2].x, rest.coins[2].y));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(state.current.coins[2].r, 0);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
