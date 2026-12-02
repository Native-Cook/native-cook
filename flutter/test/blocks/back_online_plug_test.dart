import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/states/back_online_plug/art.dart';
import 'package:native_cook_free_flutter/blocks/states/back_online_plug/back_online_plug.dart';
import 'package:native_cook_free_flutter/blocks/states/back_online_plug/demo.dart';
import 'package:native_cook_free_flutter/blocks/states/back_online_plug/motion.dart';

import '../support/port_support.dart';

BackOnlinePlugState _state(WidgetTester tester) =>
    tester.state(find.byType(BackOnlinePlug));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: BackOnlinePlugResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BackOnlinePlug(previewTime: t),
      loop: BackOnlinePlugMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo seats the plug and goes back online', (
    tester,
  ) async {
    await preparePort(tester, loadResources: BackOnlinePlugResources.load);
    await tester.pumpWidget(portView(const BackOnlinePlugDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 125);
    final state = _state(tester);
    expect(state.wasOnline, isTrue);
    expect(state.touch.manual, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    await _frames(tester, 200);
    expect(state.wasOnline, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('dragging the plug onto the socket seats it, a tap pulls it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: BackOnlinePlugResources.load);
    await tester.pumpWidget(portView(const BackOnlinePlug(autoPlay: false)));
    await tester.pump();
    final state = _state(tester);
    expect(state.wasOnline, isFalse);
    final gesture = await tester.startGesture(const Offset(132.5, 652));
    await tester.pump();
    expect(state.touch.pk, 1);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveTo(Offset(132.5 + 5.6 * i, 652 - 8.0 * i));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await _frames(tester, 70);
    expect(state.touch.vk, 1);
    expect(state.wasOnline, isTrue);
    // A tap on the seated plug pulls it out.
    await tester.tapAt(const Offset(196.5, 560));
    await _frames(tester, 90);
    expect(state.wasOnline, isFalse);
    expect(state.touch.vk, 2);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the offline screen; Try again fades on', (
    tester,
  ) async {
    await preparePort(tester, loadResources: BackOnlinePlugResources.load);
    await tester.pumpWidget(
      portView(const BackOnlinePlugDemo(), reduced: true),
    );
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 60);
    expect(await framePixels(tester), equals(first));
    expect(tester.hasRunningAnimations, isFalse);
    final state = _state(tester);
    await tester.tapAt(const Offset(196.5, 772 + 29));
    await _frames(tester, 20);
    expect(state.wasOnline, isTrue);
    expect(state.fade, 1);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
