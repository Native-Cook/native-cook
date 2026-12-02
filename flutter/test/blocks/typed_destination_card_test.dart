import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/typed_destination_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/typed_destination_card/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/typed_destination_card/typed_destination_card.dart';

import '../support/port_support.dart';

const _loop = TypedDestinationCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TypedDestinationCardState _state(WidgetTester tester) =>
    tester.state(find.byType(TypedDestinationCard));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: TypedDestinationCardPhotos.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => TypedDestinationCard(previewTime: t), t);
      expect(tester.takeException(), isNull);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TypedDestinationCard(previewTime: t),
      loop: _loop,
    );
    // Tokyo is typed and on top once its edit is done.
    await pumpAt(tester, (t) => TypedDestinationCard(previewTime: t), 2.5);
    expect(_state(tester).typed, 'Tokyo');
    expect(_state(tester).sim.to, 1);
    // Half way through deleting it again.
    await pumpAt(tester, (t) => TypedDestinationCard(previewTime: t), 3.5);
    expect(_state(tester).typed, 'To');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the next city', (tester) async {
    await preparePort(tester, loadResources: TypedDestinationCardPhotos.load);
    await tester.pumpWidget(portView(const TypedDestinationCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(state.typed, 'Paris');
    await _frames(tester, 2);
    expect(state.sim.to, 1);
    expect(state.typed, 'Tokyo');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the pill moves on, the button reports', (tester) async {
    await preparePort(tester, loadResources: TypedDestinationCardPhotos.load);
    final selected = <int>[];
    var located = 0;
    await tester.pumpWidget(
      portView(
        TypedDestinationCard(
          autoPlay: false,
          onSelect: selected.add,
          onCurrentLocation: () => located++,
        ),
      ),
    );
    await tester.pump();
    final state = _state(tester);
    final origin =
        tester.getCenter(find.byType(TypedDestinationCard)) -
        const Offset(160, 209);
    await tester.tapAt(origin + const Offset(160, 162));
    await tester.pump();
    expect(selected, [1]);
    await _frames(tester, 1.5);
    expect(state.typed, 'Tokyo');
    // The loop is off: Tokyo stays.
    await _frames(tester, 3);
    expect(state.typed, 'Tokyo');
    await tester.tapAt(origin + const Offset(160, 391));
    await tester.pump();
    expect(located, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TypedDestinationCardPhotos.load);
    await tester.pumpWidget(
      portView(const TypedDestinationCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).typed, 'Paris');
    await tester.pumpWidget(const SizedBox());
  });
}
