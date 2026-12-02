import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/cards/trip_album_folder/demo.dart';
import 'package:native_cook_free_flutter/blocks/cards/trip_album_folder/motion.dart';
import 'package:native_cook_free_flutter/blocks/cards/trip_album_folder/trip_album_folder.dart';

import '../support/port_support.dart';

const _loop = TripAlbumFolderMotion.loop;

TripAlbumFolderFrame _frame(WidgetTester tester) =>
    (tester.state(find.byType(TripAlbumFolder)) as dynamic).frame
        as TripAlbumFolderFrame;

Future<void> _frames(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.pump(const Duration(microseconds: 16667));
  }
}

Offset _folder(WidgetTester tester) =>
    tester.getCenter(find.byType(TripAlbumFolder)) + const Offset(0, -40);

void main() {
  testWidgets('paints the loop and closes it', (tester) async {
    await preparePort(tester, loadResources: TripAlbumFolderResources.load);
    for (final t in [0.0, _loop / 4, _loop / 2, _loop * 3 / 4, _loop]) {
      await pumpAt(tester, (t) => TripAlbumFolder(previewTime: t), t);
    }
    await expectLoopCloses(
      tester,
      widgetAt: (t) => TripAlbumFolder(previewTime: t),
      loop: _loop,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the untouched demo presses, then flips to Iceland', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TripAlbumFolderResources.load);
    await tester.pumpWidget(portView(const TripAlbumFolderDemo()));
    await tester.pump();
    final f = _frame(tester);
    expect(f.press, closeTo(0, 1e-3));
    expect(f.model.to, 0);
    await _frames(tester, 120); // the press begins at 0.8 s
    expect(f.press, greaterThan(.9));
    await _frames(tester, 140); // the tap at 3.4 s flips to the next album
    expect(f.model.to, 1);
    expect(find.bySemanticsLabel(RegExp('Iceland 2023')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a hold presses, a tap flips, and the loop comes back', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TripAlbumFolderResources.load);
    await tester.pumpWidget(portView(const TripAlbumFolderDemo()));
    await tester.pump();
    final f = _frame(tester);
    final g = await tester.startGesture(_folder(tester));
    await _frames(tester, 30);
    expect(f.press, greaterThan(.9));
    await g.up();
    await _frames(tester, 60);
    expect(f.press.abs(), lessThan(.02));
    expect(f.model.to, 0); // a long press does not flip
    await tester.tapAt(_folder(tester));
    await tester.pump();
    expect(f.model.to, 1);
    await _frames(tester, 30);
    await tester.tapAt(_folder(tester)); // ignored during the flip
    await tester.pump();
    expect(f.model.to, 1);
    await _frames(tester, 200); // 2 s later it goes back to the first album
    expect(f.model.to, 0);
    await _frames(tester, 140);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Reduce Motion holds Japan still; a tap cross-fades', (
    tester,
  ) async {
    await preparePort(tester, loadResources: TripAlbumFolderResources.load);
    await tester.pumpWidget(
      portView(const TripAlbumFolderDemo(), reduced: true),
    );
    await tester.pump();
    final rest = await framePixels(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.hasRunningAnimations, isFalse);
    expect(await framePixels(tester), equals(rest));
    await tester.tapAt(_folder(tester));
    await tester.pump();
    await _frames(tester, 30);
    expect(_frame(tester).model.to, 1);
    expect(_frame(tester).press, 0);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(const SizedBox());
  });
}
