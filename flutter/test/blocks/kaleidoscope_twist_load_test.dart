import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/art.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/demo.dart';
import 'package:native_cook_free_flutter/blocks/playground/kaleidoscope_twist/kaleidoscope_twist.dart';

import '../support/port_support.dart';

// Its own file (own isolate): the shader is a static that no other test may have loaded first,
// and a load started in this test's fake zone must not be awaited by a later test.

KaleidoscopeTwistState _state(WidgetTester tester) =>
    tester.state(find.byType(KaleidoscopeTwist));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// Colourful pixels in the middle of the window (the mirrored beads); the room and an empty
/// window are near grey.
int _colourful(Uint8List rgba, KtLayout l) {
  var n = 0;
  final w = portScreen.width.round();
  final r = (l.viewR * .6).round();
  for (var y = (l.cy - r).round(); y < (l.cy + r).round(); y += 3) {
    for (var x = (l.cx - r).round(); x < (l.cx + r).round(); x += 3) {
      final i = (y * w + x) * 4;
      final hi = math.max(rgba[i], math.max(rgba[i + 1], rgba[i + 2]));
      final lo = math.min(rgba[i], math.min(rgba[i + 1], rgba[i + 2]));
      if (hi - lo > 40) n++;
    }
  }
  return n;
}

void main() {
  // The app never calls load(), so the widget must (the window stayed black on the simulator).
  testWidgets(
    'the widget loads its own shader and the window shows the mirrored beads',
    (tester) async {
      await preparePort(tester);
      expect(KaleidoscopeTwistResources.program, isNull);
      await tester.pumpWidget(portView(const KaleidoscopeTwistDemo()));
      expect(KaleidoscopeTwistResources.loadStarted, isTrue);
      // The widget's load runs in the test's fake zone: give it real time and pump its completion
      // (awaiting that same future inside runAsync never finishes).
      for (var i = 0; i < 100; i++) {
        if (KaleidoscopeTwistResources.program != null) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(KaleidoscopeTwistResources.program, isNotNull);
      await _play(tester, 2); // the iris is open
      final l = _state(tester).layout!;
      expect(_colourful(await framePixels(tester), l), greaterThan(200));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
