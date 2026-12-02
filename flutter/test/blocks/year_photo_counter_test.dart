import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/year_photo_counter/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/year_photo_counter/motion.dart';
import 'package:native_cook_free_flutter/blocks/text/year_photo_counter/year_photo_counter.dart';

import '../support/port_support.dart';

const _loop = YearPhotoCounterMotion.loop;

Future<void> _load() async {
  const dir = 'lib/blocks/text/year_photo_counter/assets';
  for (final (family, file) in [
    (YearPhotoCounterFont.display, 'ArchivoExpanded-Black.ttf'),
    (YearPhotoCounterFont.mono, 'JetBrainsMono-Medium.ttf'),
  ]) {
    final bytes = ByteData.sublistView(File('$dir/$file').readAsBytesSync());
    await (FontLoader(family)..addFont(Future.value(bytes))).load();
  }
  await YearPhotoCounterResources.load();
}

YearPhotoCounterState _state(WidgetTester tester) =>
    tester.state(find.byType(YearPhotoCounter));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => YearPhotoCounter(previewTime: t),
      loop: _loop,
      between: [1.8, 3.9, 6.2, 8.4],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo rolls to 1957', (tester) async {
    await preparePort(tester, loadResources: _load);
    await tester.pumpWidget(portView(const YearPhotoCounterDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_state(tester).era, 0);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.loopTime, closeTo(2, .02));
    expect(state.index, closeTo(.75, .03));
    expect(state.era, 1);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a swipe left moves one era, and the loop carries on from it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _load);
    await tester.pumpWidget(portView(const YearPhotoCounterDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final gesture = await tester.startGesture(const Offset(300, 420));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-20, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    final state = _state(tester);
    expect(state.manual, isTrue);
    expect(state.index, closeTo(200 / 240, .01));
    await gesture.up();
    await tester.pump();
    await _frames(tester, 30);
    expect(state.index, 1);
    expect(state.era, 1);
    await tester.pump(const Duration(seconds: 2));
    await _frames(tester, 6);
    expect(state.manual, isFalse);
    expect(state.loopTime, inInclusiveRange(2.2, 2.8));
    expect(state.era, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: _load);
    await tester.pumpWidget(
      portView(const YearPhotoCounterDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).index, 0);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
