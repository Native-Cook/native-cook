import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paste_places_import/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paste_places_import/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paste_places_import/paste_places_import.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paste_places_import/scene.dart';

import '../support/port_support.dart';

PastePlacesImportState _state(WidgetTester tester) =>
    tester.state(find.byType(PastePlacesImport));

const _unit = 393 / 1206;
Offset _ref(double x, double y) => Offset(x * _unit, (y - 186) * _unit + 62);

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: PpiResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PastePlacesImport(previewTime: t),
      loop: PastePlacesImport.loop,
      between: [1.5, 3.0, 3.7, 4.3, 5.2, 6.5, 7.5, 8.2],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo pastes the note and fills the button', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PpiResources.load);
    await tester.pumpWidget(portView(const PastePlacesImportDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.frame.time, closeTo(2.0, .05));
    expect(PpiMotion.fill(state.frame.time), greaterThan(.9));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('paste fills the area, close empties it, autoplay resumes', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PpiResources.load);
    await tester.pumpWidget(portView(const PastePlacesImportDemo()));
    await tester.pump();
    await _frames(tester, 10);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.hasStrings' ? {'value': false} : null,
    );
    final state = _state(tester);
    await tester.tapAt(_ref(605, 2030));
    await tester.pump();
    await _frames(tester, 90);
    expect(state.frame.time, PpiMotion.filledAt);
    await tester.tapAt(_ref(1098, 225));
    await tester.pump();
    await _frames(tester, 60);
    expect(state.frame.time, 0);
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(state.frame.time, greaterThan(.5));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('typing stops the loop and fills the button', (tester) async {
    await preparePort(tester, loadResources: PpiResources.load);
    await tester.pumpWidget(portView(const PastePlacesImportDemo()));
    await tester.pump();
    await tester.enterText(find.byType(EditableText), 'lunch at the pier');
    await _frames(tester, 40);
    final state = _state(tester);
    expect(state.frame.draftCount, 17);
    expect(state.frame.draftFill, 1);
    final held = state.frame.time;
    await _frames(tester, 30);
    expect(state.frame.time, held);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: PpiResources.load);
    await tester.pumpWidget(
      portView(const PastePlacesImportDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
