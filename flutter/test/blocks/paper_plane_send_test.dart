import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paper_plane_send/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paper_plane_send/motion.dart';
import 'package:native_cook_free_flutter/blocks/inputs/paper_plane_send/paper_plane_send.dart';

import '../support/port_support.dart';

typedef _M = PaperPlaneSendMotion;

PaperPlaneSendState _state(WidgetTester tester) =>
    tester.state(find.byType(PaperPlaneSend));

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the film and closes the loop', (tester) async {
    await preparePort(tester, loadResources: PaperPlaneSend.loadResources);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => PaperPlaneSend(previewTime: t),
      loop: _M.loop,
      between: const [_M.loop / 4, 3.6, _M.loop / 2, 5.2, _M.loop * 3 / 4],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into the field without focusing it', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PaperPlaneSend.loadResources);
    await tester.pumpWidget(portView(const PaperPlaneSendDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 120);
    final s = _state(tester);
    expect(s.running, isTrue);
    expect(s.t, closeTo(2, .05));
    expect(s.field.text, isNotEmpty);
    expect(_M.message.startsWith(s.field.text), isTrue);
    expect(s.focus.hasFocus, isFalse);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on send jumps to the lift; a typed message flies', (
    tester,
  ) async {
    await preparePort(tester, loadResources: PaperPlaneSend.loadResources);
    // the app's WidgetsApp gives the field its Overlay
    await tester.pumpWidget(
      portView(
        Overlay(
          initialEntries: [
            OverlayEntry(builder: (_) => const PaperPlaneSend(autoPlay: false)),
          ],
        ),
      ),
    );
    await tester.pump();
    final s = _state(tester);
    expect(s.running, isFalse);
    await tester.tap(find.bySemanticsLabel('Send'));
    await _frames(tester, 6);
    expect(s.running, isTrue);
    expect(s.sends, 1);
    expect(s.t, greaterThan(_M.lift));
    // through the fold and the flight
    await _frames(tester, 180);
    expect(s.t, greaterThan(_M.pop));
    expect(tester.takeException(), isNull);
    // without autoplay the film stops at the seam
    await tester.pump(const Duration(seconds: 6));
    await _frames(tester, 2);
    expect(s.running, isFalse);

    await tester.tap(find.byType(EditableText));
    await tester.pump();
    expect(s.focus.hasFocus, isTrue);
    await tester.enterText(find.byType(EditableText), 'On my way');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await _frames(tester, 4);
    expect(s.sent, 'On my way');
    expect(s.field.text, isEmpty);
    expect(s.sends, 2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the delivered still', (tester) async {
    await preparePort(tester, loadResources: PaperPlaneSend.loadResources);
    await tester.pumpWidget(
      portView(const PaperPlaneSendDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).t, _M.reducedT);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
