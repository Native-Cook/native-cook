import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/perspective_rolodex/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/perspective_rolodex/perspective_rolodex.dart';

import '../support/port_support.dart';

final _loop = PerspectiveRolodex.loopFor(PerspectiveRolodexItem.samples.length);

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('the self-playing turn closes after one turn of the stack', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PerspectiveRolodexPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PerspectiveRolodex(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the demo brings the next card forward after 1.4 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PerspectiveRolodexPhotos.load);
    await pumpAt(tester, (t) => PerspectiveRolodex(previewTime: t), 0);
    final rest = await framePixels(tester);
    await pumpAt(tester, (t) => PerspectiveRolodex(previewTime: t), 2);
    final turned = await framePixels(tester);

    await tester.pumpWidget(portView(const PerspectiveRolodexDemo()));
    await tester.pump();
    expect(await framePixels(tester), equals(rest));
    await _frames(tester, 1.3);
    expect(await framePixels(tester), equals(rest), reason: 'still waiting');
    await _frames(tester, .7);
    expect(
      await framePixels(tester),
      equals(turned),
      reason: 'one card came forward',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag turns the stack and a tap opens the front card', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PerspectiveRolodexPhotos.load);
    final opened = <int>[];
    await tester.pumpWidget(
      portView(PerspectiveRolodex(autoPlay: false, onOpen: opened.add)),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    // One card per 80 % of the front card's height (about 164 pt): 1.2 cards, snapped to 1.
    final gesture = await tester.startGesture(const Offset(196, 300));
    for (var i = 0; i < 20; i++) {
      await gesture.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await _frames(tester, .4);
    await gesture.up();
    await tester.pump();
    await _frames(tester, 1.5);
    expect(await framePixels(tester), isNot(equals(rest)));
    await tester.tapAt(const Offset(196.5, 852 * .42));
    await tester.pump();
    await _frames(tester, 1);
    expect(opened, [1]);
    final open = await framePixels(tester);
    // A tap anywhere puts it back.
    await tester.tapAt(const Offset(196.5, 120));
    await tester.pump();
    await _frames(tester, 1);
    expect(await framePixels(tester), isNot(equals(open)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('reduced motion holds the first card', (tester) async {
    await preparePort(tester, loadResources: PerspectiveRolodexPhotos.load);
    await pumpAt(tester, (t) => PerspectiveRolodex(previewTime: t), 0);
    final rest = await framePixels(tester);
    await tester.pumpWidget(
      portView(const PerspectiveRolodexDemo(), reduced: true),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(rest));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
