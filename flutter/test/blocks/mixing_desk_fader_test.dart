import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/sliders/mixing_desk_fader/demo.dart';
import 'package:native_cook_free_flutter/blocks/sliders/mixing_desk_fader/mixing_desk_fader.dart';
import 'package:native_cook_free_flutter/blocks/sliders/mixing_desk_fader/motion.dart';

import '../support/port_support.dart';

const _frame = Duration(microseconds: 16667);

void main() {
  testWidgets('the demo plays by itself: the film rides Music down', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MixingDeskFader.loadResources);
    await tester.pumpWidget(portView(const MixingDeskFaderDemo()));
    await tester.pump();
    final state = tester.state<MixingDeskFaderState>(
      find.byType(MixingDeskFader),
    );
    final first = await framePixels(tester);
    for (var i = 0; i < 120; i++) {
      await tester.pump(_frame);
    }
    expect(tester.takeException(), isNull);
    final c = state.controller;
    expect(c.filming, isTrue);
    expect(c.t, closeTo(2, .05));
    expect(
      c.pose[2],
      lessThan(.45),
    ); // the first ride: Music down from 0.82 towards 0.40
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: MixingDeskFader.loadResources);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => MixingDeskFader(previewTime: t),
      loop: MixingDeskFader.loop,
      between: [2.5, 5.5, 7.6],
    );
  });

  testWidgets('a drag moves a fader, a tap mutes, and the film comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: MixingDeskFader.loadResources);
    int? moved;
    (int, bool)? muted;
    await tester.pumpWidget(
      portView(
        MixingDeskFader(
          onFader: (c, v) => moved = c,
          onMute: (c, m) => muted = (c, m),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(_frame);
    final state = tester.state<MixingDeskFaderState>(
      find.byType(MixingDeskFader),
    );
    final c = state.controller;
    final stageH = 852 - (190 + 34) + 28.0;
    // Guest's cap at rest (Intro: 0.62), on the stage
    final cap = MixerMotion.capOnScreen(1, .62, 0, 393, stageH);
    final g = await tester.startGesture(cap);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -6));
      await tester.pump(_frame);
    }
    expect(c.filming, isFalse);
    expect(c.pose[1], greaterThan(.66));
    await g.up();
    await tester.pump(_frame);
    expect(moved, 1);

    final mute = MixerMotion.muteOnScreen(0, c.lean, 393, stageH);
    await tester.tapAt(mute);
    for (var i = 0; i < 20; i++) {
      await tester.pump(_frame);
    }
    expect(muted, (0, true));
    expect(c.pose[8], 1);

    // 2 s after the last touch Intro is recalled, 1.5 s later the film restarts
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pump(_frame);
    expect(c.filming, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the Interview mix', (tester) async {
    await preparePort(tester, loadResources: MixingDeskFader.loadResources);
    await tester.pumpWidget(portView(const MixingDeskFader(), reduced: true));
    await tester.pump();
    await tester.pump(_frame);
    final c = tester
        .state<MixingDeskFaderState>(find.byType(MixingDeskFader))
        .controller;
    expect(c.pose[11], 1); // SFX muted, as in Interview
    expect(c.preset, 1);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
