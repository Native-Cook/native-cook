import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/text/spring_letters/demo.dart';
import 'package:native_cook_free_flutter/blocks/text/spring_letters/sim.dart';
import 'package:native_cook_free_flutter/blocks/text/spring_letters/spring_letters.dart';

import '../support/port_support.dart';

const _loop = SpringLettersPhysics.loop;

SpringLettersState _state(WidgetTester tester) =>
    tester.state<SpringLettersState>(find.byType(SpringLetters));

Future<void> _frames(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => SpringLetters(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => SpringLetters(previewTime: t),
      loop: _loop,
      between: [1.2, 3.5, 5.2, 7.0],
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drags and flings the O', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SpringLettersDemo()));
    await tester.pump();
    final sim = _state(tester).sim;
    final rest = sim.y[1];
    expect(sim.word, 0);
    await _frames(tester, 1.2);
    expect(sim.down, isTrue);
    expect(sim.held, 1);
    expect(sim.y[1], lessThan(rest - 60));
    await _frames(tester, .8);
    expect(sim.clock, closeTo(2, .05));
    expect(sim.held, -1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a finger drags a letter and a double tap changes the word', (
    tester,
  ) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SpringLetters(autoPlay: false)));
    await tester.pump();
    final sim = _state(tester).sim;
    final start = Offset(sim.x[2], sim.y[2]);
    final gesture = await tester.startGesture(start);
    await tester.pump();
    expect(sim.held, 2);
    for (var i = 1; i <= 10; i++) {
      await gesture.moveBy(
        const Offset(0, -15),
        timeStamp: Duration(milliseconds: 20 * i),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(sim.y[2], lessThan(start.dy - 60));
    await gesture.up(timeStamp: const Duration(milliseconds: 220));
    expect(sim.held, -1);
    expect(sim.vy[2], lessThan(-300)); // thrown up with the finger's speed
    await _frames(tester, 3);
    expect(sim.y[2], closeTo(start.dy, 3)); // landed and home

    await tester.tapAt(const Offset(200, 700));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(const Offset(200, 700));
    await tester.pump();
    expect(sim.word, 1);
    expect(sim.leaveAge, greaterThanOrEqualTo(0));
    await _frames(tester, 1.5);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the word at rest', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const SpringLettersDemo(), reduced: true));
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    expect(_state(tester).sim.word, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
