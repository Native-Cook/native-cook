import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/gleam_line_intro/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/gleam_line_intro/gleam_line_intro.dart';
import 'package:native_cook_free_flutter/blocks/text/gleam_line_intro/motion.dart';

import '../support/port_support.dart';

const _loop = GleamLineIntroMotion.loop;

Future<void> _fonts() async {
  const dir = 'lib/blocks/text/gleam_line_intro/assets';
  for (final (family, file) in [
    (GleamLineIntroFont.regular, 'Newsreader.ttf'),
    (GleamLineIntroFont.italic, 'NewsreaderItalic.ttf'),
  ]) {
    final bytes = ByteData.sublistView(File('$dir/$file').readAsBytesSync());
    await (FontLoader(family)..addFont(Future.value(bytes))).load();
  }
}

GleamLineIntroState _state(WidgetTester tester) =>
    tester.state(find.byType(GleamLineIntro));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _fonts);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GleamLineIntro(previewTime: t),
      loop: _loop,
      between: [2.5, 5, 6.6, 9.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo fades the last beat out and starts beat 1', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _fonts);
    await tester.pumpWidget(portView(const GleamLineIntroDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).beat, 2);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.loopTime, closeTo(2, .02));
    expect(state.beat, 0);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap skips to the next beat, and 2 s later the loop resumes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _fonts);
    await tester.pumpWidget(portView(const GleamLineIntroDemo()));
    await tester.pump();
    await _frames(tester, 150); // t = 2.5: beat 1 arriving
    await tester.tapAt(const Offset(196, 300));
    await tester.pump();
    final state = _state(tester);
    expect(state.manualBeat, 1);
    await _frames(tester, 90);
    expect(state.beat, 1);
    expect(state.outgoing, 0);
    await _frames(tester, 60); // 2.5 s after the tap: the last beat comes back
    expect(state.manualBeat, 2);
    await _frames(tester, 120);
    expect(state.manualBeat, isNull);
    expect(state.loopTime, lessThan(1));
    expect(state.beat, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the last beat', (tester) async {
    await preparePort(tester, loadResources: _fonts);
    await tester.pumpWidget(
      portView(const GleamLineIntroDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).beat, 2);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
