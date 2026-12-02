import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/inputs/attachment_tray_input/attachment_tray_input.dart';
import 'package:native_cook_free_flutter/blocks/inputs/attachment_tray_input/demo.dart';
import 'package:native_cook_free_flutter/blocks/inputs/attachment_tray_input/motion.dart';

import '../support/port_support.dart';

const _loop = AttachmentTrayInputMotion.loop;

AttachmentTrayInputState _state(WidgetTester tester) =>
    tester.state(find.byType(AttachmentTrayInput));

// The composer centred on the 393 × 852 phone.
const _origin = Offset((393 - 350) / 2, (852 - 174) / 2);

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
      widgetAt: (t) => _Stage(previewTime: t),
      loop: _loop,
      between: [1.5, 4.6, 7.6],
    );
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo drops in its first file', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(portView(const AttachmentTrayInputDemo()));
    await tester.pump();
    await _frames(tester, 120);
    final state = _state(tester);
    expect(state.live.playing, isTrue);
    expect(state.live.attached.length, 2);
    expect(state.live.attached.last.file.name, 'folder 3');
    expect(state.live.tray.at(state.now), closeTo(1, .05));
    expect(state.text.text, isEmpty);
    expect(state.focus.hasFocus, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('attach, hold to preview, cross to remove', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const Center(child: AttachmentTrayInput(autoPlay: false))),
    );
    await tester.pump();
    final state = _state(tester);
    await tester.tapAt(_origin + AttachmentTrayInputState.attachRect.center);
    await tester.pump();
    await _frames(tester, 40);
    expect(state.live.attached.length, 1);
    expect(state.canSend, isTrue);

    final chip = state.chipRect(state.live.attached.first);
    final gesture = await tester.startGesture(
      _origin + chip.centerLeft + const Offset(30, 0),
    );
    await tester.pump();
    await _frames(tester, 30);
    expect(state.live.previewOpen, isTrue);
    await gesture.up();
    await tester.pump();
    expect(state.live.previewOpen, isFalse);
    await _frames(tester, 30);

    final cross = state.crossRect(state.live.attached.first);
    await tester.tapAt(_origin + cross.center);
    await tester.pump();
    await _frames(tester, 60);
    expect(state.live.entries, isEmpty);
    expect(state.live.tray.at(state.now), closeTo(0, .01));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds the rest frame', (tester) async {
    await preparePort(tester);
    await tester.pumpWidget(
      portView(const AttachmentTrayInputDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}

/// The demo's stage around a frozen composer.
class _Stage extends StatelessWidget {
  const _Stage({super.key, required this.previewTime});
  final double previewTime;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFFFFFFFF),
    child: Center(child: AttachmentTrayInput(previewTime: previewTime)),
  );
}
