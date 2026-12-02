import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/particle_ribbon_voice/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/particle_ribbon_voice/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/particle_ribbon_voice/particle_ribbon_voice.dart';

import '../support/port_support.dart';

const _loop = PrvMotion.loop;

ParticleRibbonVoiceState _state(WidgetTester tester) =>
    tester.state<ParticleRibbonVoiceState>(find.byType(ParticleRibbonVoice));

/// Lets time pass in 50 ms frames: the live engine takes at most 50 ms a frame.
Future<void> _pass(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 20).round(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  test('the ribbon shader loads', () async {
    final p = await ui.FragmentProgram.fromAsset(
      'lib/blocks/inputs/particle_ribbon_voice/ribbon.frag',
    );
    p.fragmentShader().dispose();
  });

  testWidgets('the loop closes and every quarter paints', (tester) async {
    await preparePort(tester, loadResources: ParticleRibbonVoiceResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ParticleRibbonVoice(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the untouched demo presses and listens', (tester) async {
    await preparePort(tester, loadResources: ParticleRibbonVoiceResources.load);
    await tester.pumpWidget(portView(const ParticleRibbonVoiceDemo()));
    await tester.pump();
    final engine = _state(tester).engine;
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(tester.takeException(), isNull);
    expect(engine.playing, isTrue);
    expect(engine.mode, 1); // listening since 0.55 s
    expect(engine.ask[0], greaterThan(.9)); // "Book" heard at 0.78 s
    expect(engine.loopT, closeTo(2, .02));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'hold to talk, let go: it thinks, answers and returns to the loop',
    (tester) async {
      await preparePort(
        tester,
        loadResources: ParticleRibbonVoiceResources.load,
      );
      await tester.pumpWidget(portView(const ParticleRibbonVoiceDemo()));
      await tester.pump();
      final engine = _state(tester).engine;
      // far below the ribbon: the talk, not a parting
      final gesture = await tester.startGesture(const Offset(196, 700));
      await tester.pump(const Duration(milliseconds: 16));
      expect(engine.playing, isFalse);
      expect(engine.mode, 1);
      await _pass(tester, .6);
      await gesture.moveBy(const Offset(0, -60));
      await _pass(tester, .4);
      expect(engine.live.level, greaterThan(.3));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(engine.mode, 2);
      await _pass(tester, 2.5);
      expect(engine.mode, 3);
      expect(engine.live.words, greaterThan(0));
      await _pass(tester, 5);
      expect(engine.playing, isTrue);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a finger on the ribbon parts it', (tester) async {
    await preparePort(tester, loadResources: ParticleRibbonVoiceResources.load);
    await tester.pumpWidget(
      portView(const ParticleRibbonVoice(autoPlay: false)),
    );
    await tester.pump();
    final state = _state(tester);
    final engine = state.engine;
    final l = state.layout!;
    final x = 200.0;
    final y = l.y0 + PrvMotion.lineY(x / l.s, engine.frame) * l.s;
    final gesture = await tester.startGesture(Offset(x, y));
    await _pass(tester, .3);
    expect(engine.live.win[0], 1);
    await gesture.moveBy(const Offset(0, -50));
    await _pass(tester, .3);
    expect(engine.frame.win[1], greaterThan(.5));
    expect(engine.frame.winB[1], greaterThan(5));
    await gesture.up();
    await _pass(tester, 1);
    expect(engine.live.win[0], 0);
    expect(engine.mode, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion holds a still band', (tester) async {
    await preparePort(tester, loadResources: ParticleRibbonVoiceResources.load);
    await tester.pumpWidget(
      portView(const ParticleRibbonVoiceDemo(), reduced: true),
    );
    await tester.pump();
    await _pass(tester, 1.2);
    final rest = await framePixels(tester);
    await _pass(tester, 1);
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).engine.playing, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
