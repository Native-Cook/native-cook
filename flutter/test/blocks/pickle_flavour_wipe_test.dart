import 'dart:ui' show AppLifecycleState;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/blocks/carousels/pickle_flavour_wipe/demo.dart';
import 'package:native_cook_free_flutter/blocks/carousels/pickle_flavour_wipe/pickle_flavour_wipe.dart';

import '../support/port_support.dart';

bool _fontsLoaded = false;

Future<void> _prepare(WidgetTester tester) async {
  await preparePort(tester, systemFonts: true);
  await tester.runAsync(() async {
    if (!_fontsLoaded) {
      const asset = 'lib/blocks/carousels/pickle_flavour_wipe/assets';
      for (final (family, file) in const [
        ('PickleFlavourWipeFigtreeBlack', 'Figtree-Black.ttf'),
        ('PickleFlavourWipeFrauncesItalic', 'Fraunces-Italic.ttf'),
      ]) {
        await (FontLoader(
          family,
        )..addFont(rootBundle.load('$asset/$file'))).load();
      }
      _fontsLoaded = true;
    }
    await PickleFlavourWipe.preload();
  });
}

void main() {
  testWidgets('the diagonal bisects the frame, then the ten-second loop closes', (
    tester,
  ) async {
    await _prepare(tester);
    PickleFlavourWipe frame(double time) =>
        PickleFlavourWipe(previewTime: time);

    await pumpAt(tester, frame, 0);
    final opening = await framePixels(tester);
    // The title contains real letters instead of an unregistered test font's solid boxes.
    final widths = <int>{};
    for (var y = 172; y < 248; y++) {
      var white = 0;
      for (var x = 30; x < 360; x++) {
        final i = (393 * y + x) * 4;
        if (opening[i] > 247 && opening[i + 1] > 247 && opening[i + 2] > 247)
          white++;
      }
      widths.add(white);
    }
    expect(widths.length, greaterThan(35));

    await expectLoopCloses(
      tester,
      widgetAt: frame,
      loop: PickleFlavourWipe.loop,
      between: [1.4, 2.3, 4.9, 7, 8.2],
    );
    await pumpAt(tester, frame, 1.4);
    final pixels = await framePixels(tester);
    final left = (260 * 393 + 12) * 4;
    final right = (260 * 393 + 382) * 4;
    expect(
      pixels[left + 2],
      greaterThan(pixels[left]),
      reason: 'old purple page at left',
    );
    expect(
      pixels[right],
      greaterThan(pixels[right + 2]),
      reason: 'new red page at right',
    );
  });

  testWidgets('the untouched gallery demo reaches Lime on the first wipe', (
    tester,
  ) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const PickleFlavourWipeDemo()));
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Mango')), findsOneWidget);
    for (var i = 0; i < 120; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Lime')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('short drags cancel and a full drag advances', (tester) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const PickleFlavourWipe()));
    await tester.dragFrom(const Offset(295, 400), const Offset(-35, 0));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Mango')), findsOneWidget);

    await tester.dragFrom(const Offset(295, 400), const Offset(-180, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Lime')), findsOneWidget);
  });

  testWidgets('the gallery clock pauses while the app is inactive', (
    tester,
  ) async {
    await _prepare(tester);
    await tester.pumpWidget(portView(const PickleFlavourWipeDemo()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    final before = await framePixels(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(await framePixels(tester), equals(before));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Mango')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Lime')), findsOneWidget);
  });

  testWidgets('reduced motion keeps the rest frame until a swipe cross-fades', (
    tester,
  ) async {
    await _prepare(tester);
    await tester.pumpWidget(
      portView(const PickleFlavourWipeDemo(), reduced: true),
    );
    final still = await framePixels(tester);
    await tester.pump(const Duration(seconds: 5));
    expect(await framePixels(tester), equals(still));
    await tester.dragFrom(const Offset(290, 400), const Offset(-115, 0));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    final mixed = await framePixels(tester);
    expect(mixed, isNot(equals(still)));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.bySemanticsLabel(RegExp(r'^Flavours\. Lime')), findsOneWidget);
    expect(await framePixels(tester), isNot(equals(mixed)));
  });
}
