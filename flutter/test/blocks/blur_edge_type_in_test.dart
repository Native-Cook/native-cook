import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/blur_edge_type_in/blur_edge_type_in.dart';
import 'package:native_cook_free_flutter/blocks/text/blur_edge_type_in/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/blur_edge_type_in/motion.dart';

import '../support/port_support.dart';

const _loop = BlurEdgeMotion.loop;

Future<void> _loadFont() async {
  final bytes = File(
    'lib/blocks/text/blur_edge_type_in/assets/BebasNeue-Regular.ttf',
  ).readAsBytesSync();
  await (FontLoader(
    BlurEdgeLayout.family,
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

BlurEdgeTypeInState _state(WidgetTester tester) =>
    tester.state(find.byType(BlurEdgeTypeIn));

double _front(WidgetTester tester) {
  final state = _state(tester);
  return state.frontFor(state.layoutFor(393));
}

Future<void> _frames(WidgetTester tester, int count) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: _loadFont);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => BlurEdgeTypeIn(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types the headline in', (tester) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(portView(const BlurEdgeTypeInDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    expect(_front(tester), 0);
    await _frames(tester, 120);
    final full = _state(tester).layoutFor(393).full;
    expect(_front(tester), closeTo(full * 1.5 / 2.9, .5));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a sideways drag scrubs, and 2 s later the loop starts over', (
    tester,
  ) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(portView(const BlurEdgeTypeInDemo()));
    await tester.pump();
    await _frames(tester, 240); // holding, full
    final full = _state(tester).layoutFor(393).full;
    expect(_front(tester), full);
    final gesture = await tester.startGesture(const Offset(300, 500));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-16, 0));
      await _frames(tester, 1);
    }
    await _frames(tester, 12);
    expect(_state(tester).manual, isTrue);
    expect(_front(tester), closeTo(full - 20, .01));
    await gesture.up();
    await _frames(tester, 120);
    expect(_front(tester), closeTo(full - 20, .01));
    await _frames(tester, 30);
    expect(_front(tester), lessThan(full - 20));
    await _frames(tester, 40);
    expect(_state(tester).manual, isFalse);
    expect(_front(tester), 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the whole headline', (tester) async {
    await preparePort(tester, loadResources: _loadFont);
    await tester.pumpWidget(
      portView(const BlurEdgeTypeInDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    expect(_front(tester), _state(tester).layoutFor(393).full);
    await tester.dragFrom(const Offset(300, 500), const Offset(-100, 0));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
