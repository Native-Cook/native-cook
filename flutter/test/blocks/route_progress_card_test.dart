import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/maps/route_progress_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/maps/route_progress_card/route_progress_card.dart';

import '../support/port_support.dart';

const _loop = RouteProgressCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

RouteProgressCardState _state(WidgetTester tester) =>
    tester.state(find.byType(RouteProgressCard));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: RouteProgressCardPhotos.load);
    for (final t in [0.0, 1.0, 2.0, 4.2, 6.6, 8.3, _loop]) {
      await pumpAt(tester, (t) => RouteProgressCard(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => RouteProgressCard(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo shows Go and opens the card', (tester) async {
    await preparePort(tester, loadResources: RouteProgressCardPhotos.load);
    await tester.pumpWidget(portView(const RouteProgressCardDemo()));
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, .6);
    var (model, at) = state.shown;
    expect(model.armed, isTrue);
    expect(model.go.value(at), greaterThan(.5));
    await _frames(tester, 1.4);
    (model, at) = state.shown;
    expect(model.phase, RoutePhase.open);
    expect(model.open.value(at), closeTo(1, .05));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Go, a pill tap, then the loop resumes', (tester) async {
    await preparePort(tester, loadResources: RouteProgressCardPhotos.load);
    var started = 0;
    int? picked;
    await tester.pumpWidget(
      portView(
        RouteProgressCard(
          onStart: () => started++,
          onSelect: (i) => picked = i,
        ),
      ),
    );
    await tester.pump();
    final state = _state(tester);
    await _frames(tester, .7);
    final origin =
        tester.getCenter(find.byType(RouteProgressCard)) -
        const Offset(175, 178);
    await tester.tapAt(
      origin + const Offset(175, RouteProgressCardMotion.centerY),
    );
    await tester.pump();
    expect(started, 1);
    expect(state.live.phase, RoutePhase.open);
    await _frames(tester, 1);
    // The Driving pill sits just above the open Walking card.
    final drive = state.panels[1].frame.center;
    await tester.tapAt(origin + drive);
    await tester.pump();
    expect(picked, 1);
    await _frames(tester, 1);
    expect(state.live.shown, 1);
    expect(state.filmTime, isNull);
    await _frames(tester, 5);
    expect(state.filmTime, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the pills with Go; Go jumps open', (
    tester,
  ) async {
    await preparePort(tester, loadResources: RouteProgressCardPhotos.load);
    await tester.pumpWidget(portView(const RouteProgressCard(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    final state = _state(tester);
    expect(state.live.armed, isTrue);
    state.tapGo();
    await tester.pump();
    expect(state.live.open.value(state.now + 1), 1);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
