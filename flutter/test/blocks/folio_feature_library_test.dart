import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/demo.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/engine.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/folio_feature_library.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/motion.dart';
import 'package:native_cook_free_flutter/blocks/dashboards/folio_feature_library/parts.dart';

import '../support/port_support.dart';

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

FolioFeatureLibraryState _state(WidgetTester tester) =>
    tester.state(find.byType(FolioFeatureLibrary));

double _offset(WidgetTester tester, FflScroller id) =>
    _state(tester).controller(id).offset;

void main() {
  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FolioFeatureLibraryResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => FolioFeatureLibrary(previewTime: t),
      loop: FolioFeatureLibrary.loop,
      between: const [9.75, 13, 19.5, 29.25, 33],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo turns the carousel at 0.5 s and 1.5 s', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FolioFeatureLibraryResources.load);
    await tester.pumpWidget(portView(const FolioFeatureLibraryDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    final step = _state(tester).engine.cardWidth + 12;
    await _frames(tester, 1);
    expect(tester.takeException(), isNull);
    expect(_offset(tester, FflScroller.carousel), closeTo(step, 1));
    await _frames(tester, 1);
    expect(_offset(tester, FflScroller.carousel), closeTo(step * 2, 1));
    expect(tester.hasRunningAnimations, isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap opens the library through the lens and Back returns', (
    tester,
  ) async {
    await preparePort(tester, loadResources: FolioFeatureLibraryResources.load);
    await tester.pumpWidget(portView(const FolioFeatureLibrary()));
    await tester.pump();
    await tester.tap(find.byKey(_state(tester).featureKeys[0]));
    await _frames(tester, .5);
    final e = _state(tester).engine;
    expect(e.screen, FflScreen.loading);
    expect(e.manual, isTrue);
    await _frames(tester, 1);
    expect(e.screen, FflScreen.library);
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is FflPress && w.label == 'Back to Explore',
      ),
    );
    await _frames(tester, 1);
    expect(e.screen, FflScreen.explore);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the Explore page still', (tester) async {
    await preparePort(tester, loadResources: FolioFeatureLibraryResources.load);
    await tester.pumpWidget(
      portView(const FolioFeatureLibraryDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_offset(tester, FflScroller.carousel), 0);
    expect(_state(tester).engine.screen, FflScreen.explore);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
