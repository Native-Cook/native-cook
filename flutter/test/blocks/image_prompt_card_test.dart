import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/image_prompt_card/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/image_prompt_card/image_prompt_card.dart';
import 'package:native_cook_free_flutter/blocks/inputs/image_prompt_card/motion.dart';

import '../support/port_support.dart';

ImagePromptCardState _state(WidgetTester tester) =>
    tester.state(find.byType(ImagePromptCard));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: ImagePromptCardPhotos.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) =>
          Center(child: ImagePromptCard(autoPlay: true, previewTime: t)),
      loop: ImagePromptCardMotion.loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo attaches three photos unfocused', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ImagePromptCardPhotos.load);
    await tester.pumpWidget(portView(const ImagePromptCardDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.model.live, hasLength(3));
    expect(state.model.row.at(state.now), closeTo(1, .05));
    expect(state.focus.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the plus attaches, a badge removes, send empties the card', (
    tester,
  ) async {
    await preparePort(tester, loadResources: ImagePromptCardPhotos.load);
    String? sent;
    var images = 0;
    await tester.pumpWidget(
      portView(
        Center(
          child: ImagePromptCard(
            autoPlay: false,
            onSend: (p, i) {
              sent = p;
              images = i.length;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    final state = _state(tester);
    final origin = tester.getTopLeft(find.byType(ImagePromptCard));
    Offset at(String key) => origin + state.buttons(state.shift)[key]!.$1;

    await tester.tapAt(at('plus'));
    await tester.pump();
    await tester.tapAt(at('plus'));
    await tester.pump();
    await _frames(tester, 40);
    expect(state.model.live, hasLength(2));
    expect(state.shift, closeTo(ImagePromptCardMotion.rowHeight, .5));

    final first = state.model.live.first;
    await tester.tapAt(
      origin + state.thumbCenter(first, state.now) + const Offset(20, -20),
    );
    await tester.pump();
    await _frames(tester, 30);
    expect(state.model.live, hasLength(1));

    await tester.tapAt(origin + state.fieldRect(state.shift).center);
    await tester.pump();
    expect(state.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'A moodboard ');
    await tester.pump();
    await tester.tapAt(at('send'));
    await tester.pump();
    expect(sent, 'A moodboard');
    expect(images, 1);
    expect(state.model.busy, isTrue);
    await _frames(tester, 120);
    expect(state.model.busy, isFalse);
    expect(state.model.thumbs, isEmpty);
    expect(state.field.text, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: ImagePromptCardPhotos.load);
    await tester.pumpWidget(
      portView(const ImagePromptCardDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
