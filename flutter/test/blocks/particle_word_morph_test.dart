import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/particle_word_morph/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/particle_word_morph/engine.dart';
import 'package:native_cook_free_flutter/blocks/text/particle_word_morph/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/particle_word_morph/particle_word_morph.dart';

import '../support/port_support.dart';

typedef _M = ParticleWordMorphMetrics;

ParticleWordMorphState _state(WidgetTester tester) =>
    tester.state<ParticleWordMorphState>(find.byType(ParticleWordMorph));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('every word is sampled into 2600 places centred on the screen', () {
    final targets = ParticleWordMorphSampler.targets(portScreen, _M.words);
    expect(targets.length, 5);
    for (final (xs, ys) in targets) {
      expect(xs.length, _M.count);
      final mx = xs.reduce((a, b) => a + b) / xs.length;
      final my = ys.reduce((a, b) => a + b) / ys.length;
      expect(mx, closeTo(196.5, 30));
      expect(my, closeTo(852 * _M.wordAt, 20));
      // Sorted roughly left to right: the first particles are on the left.
      expect(xs.first, lessThan(xs.last));
    }
  });

  test('the engine repeats itself after one loop', () {
    final e = ParticleWordMorphEngine();
    e.configure(
      size: portScreen,
      bottomInset: 34,
      words: _M.words,
      palettes: _M.palettes,
      labelWidths: const [40, 40, 40, 40, 40],
      autoPlay: true,
    );
    for (var i = 0; i < 960; i++) {
      e.advance(1 / 60);
    }
    final x = List.of(e.px);
    for (var i = 0; i < 960; i++) {
      e.advance(1 / 60);
    }
    for (var i = 0; i < _M.count; i += 97) {
      expect(e.px[i], closeTo(x[i], 1e-3));
    }
    expect(e.shown, 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ParticleWordMorph(previewTime: t),
      loop: ParticleWordMorph.loop,
      between: [2, 6.6, 12],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo forms its second word within two seconds', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const ParticleWordMorphDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final engine = _state(tester).engine;
    expect(engine.shown, 0);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(engine.shown, 1);
    expect(engine.mark, greaterThan(.3));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap forms the next word; a tap on a label picks that word', (
    tester,
  ) async {
    await preparePort(tester);
    final words = <int>[];
    await tester.pumpWidget(
      portView(ParticleWordMorph(autoPlay: false, onWord: words.add)),
    );
    await tester.pump();
    final engine = _state(tester).engine;
    await tester.tapAt(const Offset(196, 300));
    await tester.pump();
    await _frames(tester, .2);
    expect(engine.shown, 1);
    // The label of the fourth word, in the row at the bottom.
    final x = engine.labelX[3] + engine.labelW[3] / 2;
    await tester.tapAt(Offset(x, engine.rowY));
    await tester.pump();
    await _frames(tester, .2);
    expect(engine.shown, 3);
    expect(words, [1, 3]);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first word', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const ParticleWordMorphDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).engine.shown, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
