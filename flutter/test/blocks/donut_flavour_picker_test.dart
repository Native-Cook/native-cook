import 'dart:typed_data';

import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/donut_flavour_picker/artwork.dart';
import 'package:native_cook_free_flutter/blocks/pickers/donut_flavour_picker/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/donut_flavour_picker/donut_flavour_picker.dart';
import 'package:native_cook_free_flutter/blocks/pickers/donut_flavour_picker/motion.dart';

import '../support/port_support.dart';

typedef _M = DonutFlavourPickerMotion;

// The doughnut in front on the test phone (393 x 852, insets 62 / 34).
const _donut = Offset(196.5, 366);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

String? _flavour(WidgetTester tester) => tester
    .getSemantics(find.bySemanticsLabel(RegExp('^Doughnut flavours')))
    .getSemanticsData()
    .value;

/// Share of bytes that differ visibly: a live frame against a preview of the same moment.
double _difference(Uint8List a, Uint8List b) {
  var n = 0;
  for (var i = 0; i < a.length; i++) {
    if ((a[i] - b[i]).abs() > 8) n++;
  }
  return n / a.length;
}

void main() {
  test('each flavour holds 1.6 s, rolls in 0.8 s and lands with a wobble', () {
    final f = DonutFlavourPickerFrame();
    _M.carousel(1.5, f);
    expect(f.index, 0);
    _M.carousel(2.0, f);
    expect(f.index, closeTo(.5, 1e-9));
    _M.carousel(2.5, f);
    expect(f.index, 1);
    expect(f.landed, closeTo(.1, 1e-9));
    _M.carousel(7.19, f);
    expect(f.index, closeTo(3, 1e-3));
    expect(_M.landing(.1), greaterThan(0));
    expect(_M.landing(.9), 0);
    expect(_M.offset(2, 0), -1);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: DonutFlavourPickerResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => DonutFlavourPicker(previewTime: t),
      loop: DonutFlavourPicker.loop,
      between: [1.8, 3.6, 4.4, 6.5],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'the untouched demo starts rolling to the next doughnut at 1.6 s',
    (tester) async {
      await preparePort(
        tester,
        loadResources: DonutFlavourPickerResources.load,
      );
      await pumpAt(tester, (t) => DonutFlavourPicker(previewTime: t), 1.9);
      final rolling = await framePixels(tester);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(portView(const DonutFlavourPickerDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _frames(tester, 1.9);
      expect(tester.takeException(), isNull);
      final live = await framePixels(tester);
      expect(_difference(live, first), greaterThan(.02));
      expect(_difference(live, rolling), lessThan(.003));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'a swipe rolls one flavour, snaps, and the loop goes on 2 s later',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(
        tester,
        loadResources: DonutFlavourPickerResources.load,
      );
      await tester.pumpWidget(
        portView(const DonutFlavourPicker(autoPlay: true)),
      );
      await tester.pump();
      await _frames(tester, .5);
      expect(_flavour(tester), 'Strawberry glaze');
      final gesture = await tester.startGesture(_donut);
      for (var i = 0; i < 8; i++) {
        await gesture.moveBy(const Offset(-20, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      expect(_flavour(tester), 'Dark chocolate');
      await _frames(tester, 1); // held: the loop does not move under the finger
      expect(_flavour(tester), 'Dark chocolate');
      await gesture.up();
      await _frames(tester, 2.3);
      expect(_flavour(tester), 'Dark chocolate');
      await _frames(tester, 1.3); // resumed 1 s into its stop, half-way at 2 s
      expect(_flavour(tester), 'Matcha drizzle');
      final node = tester.getSemantics(
        find.bySemanticsLabel(RegExp('^Doughnut flavours')),
      );
      node.owner!.performAction(node.id, SemanticsAction.decrease);
      await _frames(tester, .5);
      expect(_flavour(tester), 'Dark chocolate');
      expect(tester.takeException(), isNull);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion keeps the first flavour still and ignores swipes',
    (tester) async {
      final semantics = tester.ensureSemantics();
      await preparePort(
        tester,
        loadResources: DonutFlavourPickerResources.load,
      );
      await tester.pumpWidget(
        portView(const DonutFlavourPickerDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.dragFrom(_donut, const Offset(-200, 0));
      await tester.pump();
      expect(await framePixels(tester), equals(rest));
      expect(_flavour(tester), 'Strawberry glaze');
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
