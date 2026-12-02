import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/progress/agent_status_pill/agent_status_pill.dart';
import 'package:native_cook_free_flutter/blocks/progress/agent_status_pill/demo.dart';
import 'package:native_cook_free_flutter/blocks/progress/agent_status_pill/motion.dart';

import '../support/port_support.dart';

const _loop = AgentStatusPillMotion.loop;

AgentStatusPillState _state(WidgetTester tester) =>
    tester.state(find.byType(AgentStatusPill));

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: AgentStatusPillResources.load);
    await expectLoopCloses(
      tester,
      widgetAt: (t) => AgentStatusPill(previewTime: t),
      loop: _loop,
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo plays into Searching', (tester) async {
    await preparePort(tester, loadResources: AgentStatusPillResources.load);
    await tester.pumpWidget(portView(const AgentStatusPillDemo()));
    await tester.pump();
    final first = await framePixels(tester);
    for (var i = 0; i < 132; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    final state = _state(tester);
    expect(state.time, closeTo(2.2, .02));
    expect(AgentStatusPillMotion.done(0, state.time), isTrue);
    expect(await framePixels(tester), isNot(equals(first)));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a tap on the pill skips to the step\'s fade', (tester) async {
    await preparePort(tester, loadResources: AgentStatusPillResources.load);
    await tester.pumpWidget(portView(const AgentStatusPillDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final state = _state(tester);
    expect(state.time, closeTo(.5, .01));
    await tester.tapAt(const Offset(196.5, 852 * .4));
    await tester.pump();
    expect(state.time, closeTo(1.8, .01));
    await tester.pump(const Duration(milliseconds: 500));
    expect(state.time, closeTo(2.3, .02));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester, loadResources: AgentStatusPillResources.load);
    await tester.pumpWidget(
      portView(const AgentStatusPillDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(_state(tester).time, AgentStatusPillMotion.rest);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
