import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/maps/friend_radar_map/demo.dart';
import 'package:native_cook_free_flutter/blocks/maps/friend_radar_map/friend_radar_map.dart';
import 'package:native_cook_free_flutter/blocks/maps/friend_radar_map/motion.dart';

import '../support/port_support.dart';

const _loop = FriendRadarMapMotion.loop;

FriendRadarMapFrame _frame(WidgetTester tester) =>
    (tester.state(find.byType(FriendRadarMap)) as dynamic).frame
        as FriendRadarMapFrame;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => FriendRadarMap(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FriendRadarMap(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo glides to Anastasia and decodes her name', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FriendRadarMapDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.cur, 0);
    expect(f.prev, 2);
    await _frames(tester, 2);
    expect(f.since, closeTo(2, .05));
    expect(f.decoded(false).$2, 'ANASTASIA');
    await _frames(tester, 1.2);
    expect(f.cur, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe goes to the next friend; holding the pill orders', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const FriendRadarMap(autoPlay: false)));
    await tester.pump();
    final f = _frame(tester);
    expect(f.cur, 0);
    await tester.dragFrom(const Offset(300, 300), const Offset(-150, 0));
    await tester.pump();
    expect(f.cur, 1);
    await _frames(tester, 1);
    final hold = await tester.startGesture(const Offset(200, 852 - 34 - 54));
    await _frames(tester, 1.3);
    expect(f.fill, 1);
    await hold.up();
    await _frames(tester, 4);
    expect(f.fill, 0);
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const FriendRadarMapDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_frame(tester).decoded(true).$2, 'ANASTASIA');
    await tester.pumpWidget(const SizedBox());
  });
}
