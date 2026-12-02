import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/pickers/velvet_nap_studio/demo.dart';
import 'package:native_cook_free_flutter/blocks/pickers/velvet_nap_studio/motion.dart';
import 'package:native_cook_free_flutter/blocks/pickers/velvet_nap_studio/velvet_nap_studio.dart';

import '../support/port_support.dart';

typedef _M = VelvetNapStudioMath;

VelvetNapStudioDriver _driver(WidgetTester tester) =>
    (tester.state(find.byType(VelvetNapStudio)) as dynamic).driver
        as VelvetNapStudioDriver;
VelvetNapStudioFrame _frame(WidgetTester tester) =>
    (tester.state(find.byType(VelvetNapStudio)) as dynamic).frame
        as VelvetNapStudioFrame;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

/// A grid cell on the authored path, a fifth of the way along.
int _onPath() {
  for (var i = 0; i < 4096; i++) {
    final s = _M.grid[i * 4], d = _M.grid[i * 4 + 1];
    if (d < 6 && s > .15 && s < .3) return i;
  }
  throw StateError('no cell on the path');
}

// Art points to the 393 × 852 phone (scale 1, the art at 43, 121).
Offset _screen(Offset art) => art + const Offset(43, 121);

void main() {
  test('the shader loads', () async {
    await ui.FragmentProgram.fromAsset(
      'lib/blocks/pickers/velvet_nap_studio/nap.frag',
    );
  });

  testWidgets(
    'the authored lay: bright forward, dark reverse, rest at the cut',
    (tester) async {
      await preparePort(tester, loadResources: VelvetNapStudioResources.load);
      final i = _onPath();
      expect(_M.authoredSample(i, 0), 1);
      expect(_M.authoredSample(i, 2.4), greaterThan(1.2));
      expect(_M.authoredSample(i, 5), lessThan(.8));
      expect(_M.authoredSample(i, 7.6), 1);
      expect(_M.authoredSample(i, _M.loop), _M.authoredSample(i, 0));
    },
  );

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VelvetNapStudioResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => VelvetNapStudio(previewTime: t),
      loop: VelvetNapStudio.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('plays; a stroke lays the pile, then it relaxes and replays', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VelvetNapStudioResources.load);
    await tester.pumpWidget(portView(const VelvetNapStudioDemo()));
    await tester.pump(); // the ticker's zero
    await _frames(tester, 2);
    // The first beat: the bright forward lay has started along the path.
    final f = _frame(tester);
    expect(f.time, greaterThan(1.9));
    expect(_M.value(f, _onPath()), greaterThan(1.1));

    final d = _driver(tester);
    final g = await tester.startGesture(_screen(const Offset(80, 180)));
    await tester.pump();
    expect(d.session, isNotNull);
    for (var k = 1; k <= 12; k++) {
      await g.moveBy(
        const Offset(12, -8),
        timeStamp: Duration(milliseconds: 16 * k),
      );
      await tester.pump(const Duration(microseconds: 16667));
    }
    await _frames(tester, .2);
    expect(_frame(tester).count, greaterThan(0));
    await g.up(timeStamp: const Duration(milliseconds: 400));
    await tester.pump();
    expect(d.session, isNull);
    expect(d.eventSession, isNotNull);
    await _frames(tester, 1.5);
    expect(_frame(tester).count, greaterThan(0)); // held for 2 s
    await _frames(tester, 1.4);
    expect(d.eventSession, isNull);
    expect(_frame(tester).count, 0);
    expect(_frame(tester).time, lessThan(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swatch recolours the velvet and moves the ring', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VelvetNapStudioResources.load);
    await tester.pumpWidget(portView(const VelvetNapStudio(autoPlay: false)));
    await tester.pump();
    final d = _driver(tester);
    await tester.tapAt(const Offset(45 + 43.0 * 2, 422));
    await tester.pump();
    expect(d.selected, 2);
    await _frames(tester, 1);
    final t =
        (tester.state(find.byType(VelvetNapStudio)) as dynamic).tint
            as VelvetNapStudioTint;
    expect(t.same(VelvetNapStudioDriver.paletteTint(2)), isTrue);
    expect(d.ring(d.epoch + 100, false), 2);
    await tester.tapAt(const Offset(101, 781));
    await tester.pump();
    expect(d.yards, 3);
    await _frames(tester, 3);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion: the rest frame holds; a stroke still lays', (
    tester,
  ) async {
    await preparePort(tester, loadResources: VelvetNapStudioResources.load);
    await tester.pumpWidget(
      portView(const VelvetNapStudioDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_frame(tester).time, 0);
    final g = await tester.startGesture(_screen(const Offset(80, 180)));
    await g.moveBy(const Offset(40, -20));
    await tester.pump();
    expect(_frame(tester).count, greaterThan(0));
    expect(_frame(tester).weights[_frame(tester).count - 1], 1);
    await g.up();
    await tester.pumpWidget(const SizedBox());
  });
}
