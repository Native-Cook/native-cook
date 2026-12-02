import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_playlist_folder/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_playlist_folder/glass_playlist_folder.dart';
import 'package:native_cook_free_flutter/blocks/cards/glass_playlist_folder/motion.dart';

import '../support/port_support.dart';

const _loop = GlassPlaylistFolderMotion.loop;

dynamic _state(WidgetTester tester) =>
    tester.state(find.byType(GlassPlaylistFolder));
GlassPlaylistFolderFrame _frame(WidgetTester tester) =>
    _state(tester).frame as GlassPlaylistFolderFrame;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: GlassPlaylistFolderResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => GlassPlaylistFolder(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => GlassPlaylistFolder(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo clicks the folder open', (tester) async {
    await preparePort(tester, loadResources: GlassPlaylistFolderResources.load);
    await tester.pumpWidget(portView(const GlassPlaylistFolderDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.s.open, 0);
    await _frames(tester, 120); // the cursor glides in, then the click at 2 s
    expect(f.t, closeTo(2, .03));
    expect(f.s.target, 1);
    await _frames(tester, 30);
    expect(f.s.open, greaterThan(.5));
    expect(f.s.covers[0], greaterThan(.2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('drag opens the folder, a tap closes it, Play presses', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPlaylistFolderResources.load);
    await tester.pumpWidget(portView(const GlassPlaylistFolderDemo()));
    await tester.pump();
    final f = _frame(tester);
    final size = tester.getSize(find.byType(GlassPlaylistFolder));
    final top = tester
        .widget<MediaQuery>(find.byType(MediaQuery).last)
        .data
        .padding
        .top;
    final c = Offset(size.width / 2, top + 318);
    final g = await tester.startGesture(c);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, -12));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(f.s.open, greaterThan(.6));
    await g.up();
    await _frames(tester, 60);
    expect(f.s.target, 1);
    expect(f.s.open, closeTo(1, .05));
    await tester.tapAt(c + const Offset(0, 40));
    await _frames(tester, 60);
    expect(f.s.target, 0);
    expect(f.s.open, closeTo(0, .05));
    final play = await tester.startGesture(
      tester.getCenter(find.bySemanticsLabel('Play')),
    );
    await _frames(tester, 6);
    expect(f.press, greaterThan(.5));
    await play.up();
    await _frames(tester, 60);
    expect(f.press.abs(), lessThan(.01));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion shows the open folder and holds still', (
    tester,
  ) async {
    await preparePort(tester, loadResources: GlassPlaylistFolderResources.load);
    await tester.pumpWidget(
      portView(const GlassPlaylistFolderDemo(), reduced: true),
    );
    await tester.pump();
    expect(_frame(tester).s.open, 1);
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.pumpWidget(const SizedBox());
  });
}
