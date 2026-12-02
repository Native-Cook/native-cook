import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/postcard_stamp_cancel/art.dart';
import 'package:native_cook_free_flutter/blocks/cards/postcard_stamp_cancel/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/postcard_stamp_cancel/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/postcard_stamp_cancel/postcard_stamp_cancel.dart';

import '../support/port_support.dart';

typedef _M = PostcardStampCancelMotion;

// Design space on the test phone: k = 756 / 759, centred, below the 62 pt inset.
const _k = 756 / 759;
Offset _screen(Offset design) =>
    Offset((393 - 393 * _k) / 2 + design.dx * _k, 62 + design.dy * _k);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

PostcardStampCancelPose _pose(WidgetTester tester) =>
    (tester.state(find.byType(PostcardStampCancel)) as dynamic).pose
        as PostcardStampCancelPose;

void main() {
  test('the loop lifts, prints, rolls the counter and turns the card', () {
    final p = PostcardStampCancelPose();
    _M.autoPose(2.4, p);
    expect(p.x, closeTo(_M.target.dx, 1e-9));
    _M.autoPose(3.3, p);
    expect(p.ink, 1);
    _M.autoPose(4.0, p);
    expect(p.count, 1);
    _M.autoPose(6.5, p);
    expect(p.flip, closeTo(180, 1e-9));
    _M.autoPose(8.99, p);
    expect(p.flip, closeTo(360, 1e-9));
    expect(p.count, 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PostcardStampCancelResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PostcardStampCancel(previewTime: t),
      loop: PostcardStampCancel.loop,
      between: [2.25, 2.9, 4.5, 6.75],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo lifts the handstamp off its pad at 1.4 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PostcardStampCancelResources.load);
    await tester.pumpWidget(portView(const PostcardStampCancelDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_pose(tester).h, 0);
    await _frames(tester, 2);
    expect(tester.takeException(), isNull);
    expect(_pose(tester).h, greaterThan(.9));
    expect(_pose(tester).x, greaterThan(_M.padX + 50));
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'dragging the handstamp onto the stamp prints it; a tap turns the card',
    (tester) async {
      await preparePort(
        tester,
        loadResources: PostcardStampCancelResources.load,
      );
      await tester.pumpWidget(
        portView(const PostcardStampCancel(autoPlay: false)),
      );
      await tester.pump();
      final gesture = await tester.startGesture(
        _screen(const Offset(_M.padX, _M.padY)),
      );
      await tester.pump();
      final steps = 12;
      final delta =
          (_screen(_M.target) - _screen(const Offset(_M.padX, _M.padY))) /
          steps.toDouble();
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(delta);
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await _frames(tester, 1.6);
      expect(_pose(tester).ink, closeTo(1, 1e-9));
      expect(_pose(tester).count, closeTo(1, 1e-9));

      await tester.tapAt(_screen(const Offset(100, 200)));
      await _frames(tester, 1.2);
      expect(_pose(tester).flip, closeTo(180, 2));
      // Two seconds after the last touch everything goes home.
      await _frames(tester, 2);
      expect(_pose(tester).flip, closeTo(0, 1e-9));
      expect(_pose(tester).ink, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion shows the card cancelled and nothing plays', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PostcardStampCancelResources.load);
    await tester.pumpWidget(
      portView(const PostcardStampCancelDemo(), reduced: true),
    );
    await tester.pump();
    expect(_pose(tester).ink, 1);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
