import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/onboarding/ember_glow_story/demo.dart';
import 'package:native_cook_free_flutter/blocks/onboarding/ember_glow_story/ember_glow_story.dart';

import '../support/port_support.dart';

void main() {
  testWidgets(
    'paints the word beats, amber streak and flood, then closes in pixels',
    (tester) async {
      await preparePort(tester, systemFonts: true);
      await expectLoopCloses(
        tester,
        widgetAt: (time) => EmberGlowStory(previewTime: time),
        loop: EmberGlowStory.loop,
        between: [2.5, 3.25, 4.6, 5.3, 7.4, 8.2, 9.75, 10.5],
      );
    },
  );

  testWidgets('untouched demo advances at 2.6 seconds', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const EmberGlowStoryDemo()));
    await tester.pump();
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.bySemanticsLabel(RegExp(r'^Industrial')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 650));
    expect(
      find.bySemanticsLabel(
        'But every person has their own unique energy rhythm',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tap, drag back, finish and restart the story', (tester) async {
    await preparePort(tester);
    final visited = <int>[];
    var completions = 0;
    await tester.pumpWidget(
      portView(
        EmberGlowStory(onPageChange: visited.add, onDone: () => completions++),
      ),
    );
    final button = find.bySemanticsLabel('Next');
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.dragFrom(const Offset(160, 320), const Offset(0, 85));
    await tester.pump(const Duration(milliseconds: 700));
    for (var i = 0; i < 3; i++) {
      await tester.tap(button);
      await tester.pump(const Duration(milliseconds: 700));
    }
    await tester.tap(find.bySemanticsLabel('Unlock'));
    await tester.pump(const Duration(milliseconds: 850));
    expect(visited, [1, 0, 1, 2, 3, 0]);
    expect(completions, 1);
    expect(button, findsOneWidget);
  });

  testWidgets('autoplay resumes three seconds after the finger first lands', (
    tester,
  ) async {
    await preparePort(tester);
    final visited = <int>[];
    await tester.pumpWidget(
      portView(EmberGlowStory(autoPlay: true, onPageChange: visited.add)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2700));
    expect(visited, [1]);

    final finger = await tester.startGesture(const Offset(160, 300));
    await finger.moveBy(const Offset(40, 0));
    await tester.pump(const Duration(seconds: 2));
    await finger.up();
    expect(visited, [1]);
    await tester.pump(const Duration(milliseconds: 1100));
    expect(visited, [1, 0]);
  });

  testWidgets('reduced motion holds the glow at rest', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const EmberGlowStory(), reduced: true));
    await tester.pump();
    final opening = await framePixels(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(await framePixels(tester), equals(opening));
    await tester.tap(find.bySemanticsLabel('Next'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final green = await framePixels(tester);
    expect(green, isNot(equals(opening)));
    await tester.pump(const Duration(seconds: 4));
    expect(await framePixels(tester), equals(green));
  });
}
