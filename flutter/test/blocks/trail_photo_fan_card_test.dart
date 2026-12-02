import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/trail_photo_fan_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/trail_photo_fan_card/trail_photo_fan_card.dart';

import '../support/port_support.dart';

const _loop = TrailPhotoFanCardMotion.loop;

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

TrailPhotoFanCardState _state(WidgetTester tester) =>
    tester.state(find.byType(TrailPhotoFanCard));

double _fan(TrailPhotoFanCardState s) {
  final (model, t) = s.shown;
  return model.photos[2].at(t);
}

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrailPhotoFanCardPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => Center(child: TrailPhotoFanCard(previewTime: t)),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses the card and fans the photos', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TrailPhotoFanCardPhotos.load);
    await tester.pumpWidget(portView(const TrailPhotoFanCardDemo()));
    await tester.pump();
    final state = _state(tester);
    expect(_fan(state), 0);
    await _frames(tester, 2);
    expect(_fan(state), closeTo(1, .05)); // pressed at 0.8 s
    expect(state.shown.$1.open, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'a press fans the deck, letting go folds it, then the loop returns',
    (tester) async {
      await preparePort(tester, loadResources: TrailPhotoFanCardPhotos.load);
      var taps = 0;
      await tester.pumpWidget(
        portView(Center(child: TrailPhotoFanCard(onPress: () => taps++))),
      );
      await tester.pump();
      final state = _state(tester);
      final center = tester.getCenter(find.byType(TrailPhotoFanCard));
      final gesture = await tester.startGesture(center);
      await _frames(tester, 1);
      expect(state.held, isTrue);
      expect(_fan(state), closeTo(1, .05));
      await gesture.up();
      expect(taps, 1);
      await _frames(tester, 1);
      expect(_fan(state), closeTo(0, .02));
      expect(state.paused, isTrue);
      await _frames(tester, 1.2);
      expect(
        state.paused,
        isFalse,
      ); // 2 s after the touch the loop starts again
      expect(state.filmTime, lessThan(.5));
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: TrailPhotoFanCardPhotos.load);
    await tester.pumpWidget(
      portView(const TrailPhotoFanCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
