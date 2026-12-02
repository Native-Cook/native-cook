import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/prismatic_game_profile/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/prismatic_game_profile/prismatic_game_profile.dart';
import 'package:native_cook_free_flutter/blocks/cards/prismatic_game_profile/scene.dart';

import '../support/port_support.dart';

const _frame = Duration(microseconds: 16667);

void main() {
  const loop = PrismaticGameProfile.loop;

  testWidgets('prismatic game profile: shaders and artwork load', (
    tester,
  ) async {
    await tester.runAsync(() async {
      for (final name in ['card', 'badge', 'caustic']) {
        await ui.FragmentProgram.fromAsset(
          'lib/blocks/cards/prismatic_game_profile/prismatic_$name.frag',
        );
      }
      await PrismaticResources.load();
    });
    expect(PrismaticResources.ready, isTrue);
  });

  testWidgets('prismatic game profile: paints the loop and closes it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PrismaticResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PrismaticGameProfile(previewTime: t),
      loop: loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'prismatic game profile: the untouched demo browses to the Crown',
    (tester) async {
      await preparePort(tester, loadResources: PrismaticResources.load);
      await tester.pumpWidget(portView(const PrismaticGameProfileDemo()));
      await tester.pump();
      final state = tester.state<PrismaticGameProfileState>(
        find.byType(PrismaticGameProfile),
      );
      final first = await framePixels(tester);
      expect(state.engine.selected, 1, reason: 'rests on the Shield');
      for (var i = 0; i < 90; i++) {
        await tester.pump(_frame);
      }
      expect(
        state.engine.selected,
        0,
        reason: 'the first beat moves the rail to the Crown',
      );
      expect(state.engine.raw.light.material, 0, reason: 'and lights its gold');
      for (var i = 0; i < 30; i++) {
        await tester.pump(_frame);
      }
      expect(state.time, closeTo(2, .05));
      expect(await framePixels(tester), isNot(equals(first)));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'prismatic game profile: pulling the badge up peels the card, then the showcase returns',
    (tester) async {
      await preparePort(tester, loadResources: PrismaticResources.load);
      await tester.pumpWidget(portView(const PrismaticGameProfile()));
      await tester.pump();
      final state = tester.state<PrismaticGameProfileState>(
        find.byType(PrismaticGameProfile),
      );
      final rail = state.layout.source.rail;
      final gesture = await tester.startGesture(Offset(rail.x, rail.y));
      for (var i = 1; i <= 10; i++) {
        await gesture.moveBy(const Offset(0, -12));
        await tester.pump(_frame);
      }
      expect(state.engine.manual, isTrue, reason: 'the finger owns the card');
      expect(state.engine.kind, 1);
      expect(
        state.engine.progress,
        closeTo(1, .01),
        reason: '120 pt of pull forms the card',
      );
      await gesture.up();
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.pump(_frame);
      }
      expect(state.engine.progress, 1);
      expect(
        state.engine.content,
        closeTo(1, .001),
        reason: 'Player Card copy and Back button shown',
      );
      // 2 s after the last touch the card closes and the showcase restarts at rest.
      for (var i = 0; i < 200; i++) {
        await tester.pump(_frame);
      }
      expect(state.engine.manual, isFalse);
      expect(state.engine.kind, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('prismatic game profile: reduced motion holds the rest frame', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PrismaticResources.load);
    await pumpAt(tester, (t) => PrismaticGameProfile(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(
      portView(const PrismaticGameProfile(), reduced: true),
    );
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
