import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/ghost_complete_field/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/ghost_complete_field/ghost_complete_field.dart';
import 'package:native_cook_free_flutter/blocks/inputs/ghost_complete_field/motion.dart';

import '../support/port_support.dart';

GhostCompleteFieldState _state(WidgetTester tester) =>
    tester.state(find.byType(GhostCompleteField));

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
      widgetAt: (t) => GhostCompleteField(previewTime: t),
      loop: GhostCompleteFieldMotion.loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo types into Cc and shows the domain chips', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const GhostCompleteFieldDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    await _frames(tester, 90);
    final state = _state(tester);
    expect(state.mode, 0);
    expect(state.ccPose.n, GhostCompleteFieldMotion.ccTyped.length);
    expect(state.chipsPose.show, greaterThan(0));
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'typing in the body suggests, the keycap accepts, and the loop returns',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(portView(const GhostCompleteFieldDemo()));
      await tester.pump();
      final state = _state(tester);
      state.bodyFocus.requestFocus();
      await tester.pump();
      expect(state.mode, 1);
      await tester.enterText(find.byType(EditableText).last, 'thanks for get');
      await _frames(tester, 40);
      final body = state.body!;
      expect(body.pending, 'ting back to me so quickly.');
      await _frames(tester, 30);
      expect(state.bodyPose.keycap, greaterThan(.9));
      body.accept();
      await _frames(tester, 40);
      expect(state.bodyText.text, 'thanks for getting back to me so quickly.');
      state.dismissKeyboard();
      for (var i = 0; i < 80; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(state.mode, 0);
      expect(state.bodyText.text, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Reduce Motion holds the filled frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const GhostCompleteFieldDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).bodyPose.n, GhostCompleteFieldMotion.bodyFull.length);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
