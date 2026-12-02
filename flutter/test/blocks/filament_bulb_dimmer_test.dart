import 'dart:ui' show Tristate;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/filament_bulb_dimmer/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/filament_bulb_dimmer/filament_bulb_dimmer.dart';
import 'package:native_cook_free_flutter/blocks/cards/filament_bulb_dimmer/motion.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

SemanticsNode _node(String label) =>
    find.semantics.byLabel(label).evaluate().single;

void main() {
  test(
    'the film swings, dims, recolours, switches off and on, and rests where it began',
    () {
      final a = FbdFrame(), b = FbdFrame();
      FbdMotion.frameAt(0, a);
      FbdMotion.frameAt(10 - 1e-9, b);
      expect(b.th, closeTo(a.th, 1e-3));
      expect(b.heat, closeTo(a.heat, 1e-2));
      FbdMotion.frameAt(2.8, b);
      expect(b.level, lessThan(.5));
      FbdMotion.frameAt(8.6, b);
      expect(b.on, 0);
      expect(FbdMotion.off, inInclusiveRange(8.12, 8.42));
    },
  );

  testWidgets('paints every quarter of the film and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FbdResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FilamentBulbDimmer(previewTime: t),
      loop: FilamentBulbDimmer.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo grabs and swings the bulb within two seconds',
    (tester) async {
      await preparePort(tester, loadResources: FbdResources.load);
      await tester.pumpWidget(portView(const FilamentBulbDimmerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _frames(tester, 2);
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isTrue);
      // The ghost finger grabbed the bulb at 0.42 s and let it swing from 1.3 s.
      final FbdFrame f =
          (tester.state(find.byType(FilamentBulbDimmer)) as dynamic).frame;
      expect(f.th.abs() + f.s.abs(), greaterThan(.05));
      expect(await framePixels(tester), isNot(equals(first)));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a tap on the bulb switches it off, the arc sets the level, a swatch the colour',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(tester, loadResources: FbdResources.load);
      await tester.pumpWidget(portView(const FilamentBulbDimmerDemo()));
      await tester.pump();
      await _frames(tester, .2);
      final l = FbdLayout(393, 852, 62, 34);
      await tester.tapAt(Offset(l.anchorX, l.restY + 2.7 * l.r));
      await _frames(tester, .3);
      expect(
        _node('Living Room Lamp').flagsCollection.isToggled,
        Tristate.isFalse,
      );
      // The left foot of the arc: level near zero.
      await tester.tapAt(Offset(l.cx - (l.rOut + l.rIn) / 2, l.cy + l.leg - 2));
      await _frames(tester, .3);
      expect(
        int.parse(_node('Intensity').value.split(' ').first),
        lessThan(30),
      );
      await tester.tapAt(Offset(FbdTheme.xs[0] * l.sx, l.dotsY));
      await _frames(tester, 1);
      expect(_node('Violet light').flagsCollection.isSelected, Tristate.isTrue);
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the lit rest frame', (tester) async {
    await preparePort(tester, loadResources: FbdResources.load);
    await tester.pumpWidget(
      portView(const FilamentBulbDimmerDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
