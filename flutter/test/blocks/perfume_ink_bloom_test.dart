import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/details/perfume_ink_bloom/art.dart';
import 'package:native_cook_free_flutter/blocks/details/perfume_ink_bloom/demo.dart';
import 'package:native_cook_free_flutter/blocks/details/perfume_ink_bloom/driver.dart';
import 'package:native_cook_free_flutter/blocks/details/perfume_ink_bloom/motion.dart';
import 'package:native_cook_free_flutter/blocks/details/perfume_ink_bloom/perfume_ink_bloom.dart';

import '../support/port_support.dart';

const _loop = PerfumeInkBloomMotion.loop;

PerfumeInkBloomDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(PerfumeInkBloom)) as dynamic).driver
        as PerfumeInkBloomDriver;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  test('the shader loads', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await ui.FragmentProgram.fromAsset(
      'lib/blocks/details/perfume_ink_bloom/perfume_ink_bloom.frag',
    );
  });

  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: PerfumeInkBloomResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => PerfumeInkBloom(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PerfumeInkBloom(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sprays within its first second', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PerfumeInkBloomResources.load);
    await tester.pumpWidget(portView(const PerfumeInkBloomDemo()));
    await tester.pump();
    final d = _driver(tester);
    expect(d.frame.age, -1);
    await _frames(tester, 120);
    expect(d.frame.age, greaterThan(1)); // sprayed at 0.75 s
    expect(
      d.frame.condense,
      greaterThan(0),
    ); // the mist starts to settle on the notes
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap sprays, a drag tilts, then the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PerfumeInkBloomResources.load);
    await tester.pumpWidget(portView(const PerfumeInkBloomDemo()));
    await tester.pump();
    final d = _driver(tester);
    final s = 393 / 402;
    final bottle = Offset(163 * s, 62 + 238 * (852 - 96) / 778);
    await tester.tapAt(bottle);
    await tester.pump();
    await _frames(tester, 6);
    expect(d.autoPlaying, isFalse);
    expect(d.frame.age, inInclusiveRange(0, .2));
    expect(d.frame.press, greaterThan(.3)); // the cap goes down

    final gesture = await tester.startGesture(bottle);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(const Offset(12, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(d.frame.tilt, greaterThan(.2));
    await gesture.up();
    // The spray runs out after 6.9 s, the slosh settles, two quiet seconds: the film again.
    for (var i = 0; i < 200 && !d.autoPlaying; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(d.autoPlaying, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: PerfumeInkBloomResources.load);
    await tester.pumpWidget(
      portView(const PerfumeInkBloomDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
