import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/navigation/notch_radial_menu/demo.dart';
import 'package:native_cook_free_flutter/blocks/navigation/notch_radial_menu/motion.dart';
import 'package:native_cook_free_flutter/blocks/navigation/notch_radial_menu/notch_radial_menu.dart';

import '../support/port_support.dart';

typedef _K = NotchRadialMenuMetrics;

NotchRadialMenuState _state(WidgetTester tester) =>
    tester.state(find.byType(NotchRadialMenu));

Future<void> _play(WidgetTester tester, double seconds) async {
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
  expect(tester.takeException(), isNull);
}

Widget _stage(double t) => ColoredBox(
  color: const Color(0xFF120B24),
  child: Center(
    child: SizedBox(height: 440, child: NotchRadialMenu(previewTime: t)),
  ),
);

// The demo's component origin: the 440 pt box centred in the safe area, the 340 x 204 menu in it.
const _origin = Offset(
  (393 - _K.width) / 2,
  62 + (852 - 62 - 34) / 2 - _K.height / 2,
);
const _button = Offset(
  196.5,
  62 + (852 - 62 - 34) / 2 - _K.height / 2 + _K.barTop,
);

Offset _chip(int i) {
  final p = NotchRadialMenuPlace();
  notchRadialMenuPlace(i, 3, 1, p);
  return _origin + Offset(p.x, p.y);
}

void main() {
  test('the film opens, picks Message, opens again and picks Voice note', () {
    final m = NotchRadialMenuModel(3);
    NotchRadialMenuFilm.at(.5, m);
    expect(m.isOpen, isFalse);
    NotchRadialMenuFilm.at(2, m);
    expect(m.isOpen, isTrue);
    expect(m.chips[0].value(m.now), closeTo(1, .02));
    NotchRadialMenuFilm.at(2.5, m);
    expect(m.pulse[1].value(m.now), greaterThan(.5));
    NotchRadialMenuFilm.at(3.5, m);
    expect(m.isOpen, isFalse);
    expect(m.chips[1].value(m.now), lessThan(.05));
    NotchRadialMenuFilm.at(5.5, m);
    expect(m.pulse[2].value(m.now), greaterThan(.5));
    NotchRadialMenuFilm.at(6.99, m);
    expect(m.busy(), isFalse);
    expect(m.open.value(m.now), 0);
  });

  testWidgets('paints every quarter of the loop and ends where it began', (
    tester,
  ) async {
    await preparePort(tester);
    await expectLoopCloses(
      tester,
      widgetAt: _stage,
      loop: NotchRadialMenu.loop,
      between: const [1.6, 2.6, 4.9, 5.6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'plays; a tap opens, a chip picks, a tab switches; 2 s later it loops again',
    (tester) async {
      await preparePort(tester);
      final picks = <int>[];
      await tester.pumpWidget(portView(const NotchRadialMenuDemo()));
      await tester.pump();
      final first = await framePixels(tester);
      await _play(tester, 2); // the first beat: the button opens the fan at 1 s
      expect(_state(tester).shown.isOpen, isTrue);
      expect(await framePixels(tester), isNot(equals(first)));
      await _play(tester, 5);
      expect(_state(tester).shown.isOpen, isFalse);
      expect(await framePixels(tester), equals(first)); // one loop later

      await tester.pumpWidget(
        portView(
          ColoredBox(
            color: const Color(0xFF120B24),
            child: SafeArea(
              child: Center(
                child: SizedBox(
                  height: 440,
                  width: double.infinity,
                  child: NotchRadialMenu(onSelect: picks.add),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tapAt(_button);
      await tester.pump();
      expect(_state(tester).owned, isTrue);
      expect(_state(tester).live.isOpen, isTrue);
      await _play(tester, .8);
      await tester.tapAt(_chip(0));
      expect(picks, [0]);
      await _play(tester, .8);
      expect(_state(tester).live.isOpen, isFalse);
      await tester.tapAt(
        _origin + const Offset(_K.width - _K.tabInset, _K.barTop + 40),
      );
      await tester.pump();
      expect(_state(tester).live.tab, 1);
      // Quiet for 2 s: the first tab comes back and the film starts over.
      await _play(tester, 2.8);
      expect(_state(tester).owned, isFalse);
      expect(_state(tester).shown.tab, 0);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Reduce Motion: no loop, a tap opens in place and the ticker sleeps',
    (tester) async {
      await preparePort(tester);
      await tester.pumpWidget(
        portView(const NotchRadialMenuDemo(), reduced: true),
      );
      await tester.pump();
      final rest = await framePixels(tester);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), equals(rest));
      await tester.tapAt(_button);
      await tester.pump();
      await _play(tester, .3);
      expect(_state(tester).live.isOpen, isTrue);
      expect(tester.hasRunningAnimations, isFalse);
      expect(await framePixels(tester), isNot(equals(rest)));

      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(find.semantics.byLabel('Close menu'), findsOne);
      expect(find.semantics.byLabel('Message'), findsOne);
      semantics.dispose();
      await tester.pumpWidget(const SizedBox());
    },
  );
}
