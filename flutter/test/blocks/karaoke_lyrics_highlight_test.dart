import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/karaoke_lyrics_highlight/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/karaoke_lyrics_highlight/karaoke_lyrics_highlight.dart';
import 'package:native_cook_free_flutter/blocks/text/karaoke_lyrics_highlight/motion.dart';

import '../support/port_support.dart';

const _loop = KaraokeLyricsHighlightTimeline.loop;

KaraokeLyricsHighlightState _state(WidgetTester tester) =>
    tester.state(find.byType(KaraokeLyricsHighlight));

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
      widgetAt: (t) => KaraokeLyricsHighlight(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo sings the first line', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KaraokeLyricsHighlightDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester).shown;
    expect(s.line, 0);
    expect(s.tau, closeTo(2, .02));
    expect(
      KaraokeLyricsHighlightState.fill(
        0,
        KaraokeLyricsHighlightSong.chorus[0][3],
        s,
      ),
      1,
    );
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on a line jumps the song to it', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KaraokeLyricsHighlightDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    final layout = state.layout(393);
    final y = 852 * .3 + layout.top(2) - layout.offset(state.shown.scroll) + 10;
    await tester.tapAt(Offset(120, y));
    await tester.pump();
    await _frames(tester, 30);
    expect(state.shown.line, 2);
    expect(state.shown.tau, closeTo(.5, .03));
    await _frames(tester, 40);
    expect(state.shown.scroll, closeTo(2, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a drag scrolls the lyrics, and 2 s later the loop restarts', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const KaraokeLyricsHighlightDemo()));
    await tester.pump();
    await _frames(tester, 30);
    final state = _state(tester);
    final gesture = await tester.startGesture(const Offset(200, 500));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 16));
    expect(state.shown.scroll, greaterThan(.5));
    final tau = state.shown.tau;
    await _frames(tester, 30);
    expect(state.shown.tau, tau); // the fill pauses under the finger
    await gesture.up();
    await _frames(tester, 170); // 2 s quiet, 0.6 s return, then the loop
    expect(state.shown.line, 0);
    expect(state.shown.tau, lessThan(.3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the first line sung', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const KaraokeLyricsHighlightDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).shown.tau, KaraokeLyricsHighlightTimeline.slot);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
