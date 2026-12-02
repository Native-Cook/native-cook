import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/glow_border_chatbar/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/glow_border_chatbar/glow_border_chatbar.dart';
import 'package:native_cook_free_flutter/blocks/inputs/glow_border_chatbar/motion.dart';

import '../support/port_support.dart';

GlowBorderChatbarState _state(WidgetTester tester) =>
    tester.state(find.byType(GlowBorderChatbar));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => ColoredBox(
        color: const Color(0xFF000000),
        child: Center(child: GlowBorderChatbar(autoPlay: true, previewTime: t)),
      ),
      loop: GlowBorderChatbarMetrics.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the prompt and flares the border', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlowBorderChatbarDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 70);
    final state = _state(tester);
    expect(state.model.playing, isTrue);
    expect(state.model.draft, isNotEmpty);
    expect('Plan a weekend in Lisbon'.startsWith(state.model.draft), isTrue);
    expect(state.now - state.model.flareAt, lessThan(1));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a chip fills the field, send clears it, the picker cycles', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GlowBorderChatbarDemo()));
    await tester.pump();
    final state = _state(tester);
    await tester.tap(find.text('Create image'));
    await _frames(tester, 10);
    expect(state.model.playing, isFalse);
    expect(state.field.text, 'Create image');
    expect(state.model.hasText, isTrue);
    state.send();
    await _frames(tester, 30);
    expect(state.field.text, isEmpty);
    expect(state.model.ghost, 'Create image');
    state.nextModel();
    await _frames(tester, 20);
    expect(state.modelIndex, 1);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(state.model.playing, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GlowBorderChatbarDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
