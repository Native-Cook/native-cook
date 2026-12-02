import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

// What every block test repeats: the phone, resources, frozen frames, pixels, the loop check and a
// PNG for the eye. Import as `import '../support/port_support.dart';` from `test/blocks/`.

/// The gallery's reference phone (iPhone 18 Pro, points) and its safe area.
const portScreen = Size(393, 852);
const portInsets = EdgeInsets.only(top: 62, bottom: 34);
const _frameKey = Key('port-frame');

/// Sets the test surface to the phone at 1 px per point and runs [loadResources] (a block's static
/// `Resources.load`: shaders and assets never finish inside fake async) for real. Call first.
Future<void> preparePort(WidgetTester tester, {Future<void> Function()? loadResources, bool systemFonts = false}) async {
  tester.view.physicalSize = portScreen;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (loadResources != null) await tester.runAsync(loadResources);
  if (systemFonts) await loadSystemFonts(tester);
}

/// [child] on the phone: a 393×852 MediaQuery with the insets, [reduced] motion and [textScale],
/// inside the RepaintBoundary [framePixels] and [savePng] read.
Widget portView(Widget child, {bool reduced = false, EdgeInsets padding = portInsets, double textScale = 1}) => MediaQuery(
  data: MediaQueryData(
    size: portScreen,
    padding: padding,
    viewPadding: padding,
    disableAnimations: reduced,
    textScaler: TextScaler.linear(textScale),
  ),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(key: _frameKey, child: child),
  ),
);

/// Pumps the block frozen at loop time [t]: `pumpAt(tester, (t) => Block(previewTime: t), 2.5)`.
/// For a playing block use `pumpWidget(portView(...))`, one bare `pump()` (the ticker's zero),
/// then `pump(duration)`.
Future<void> pumpAt(WidgetTester tester, Widget Function(double t) widgetAt, double t, {bool reduced = false}) async {
  await tester.pumpWidget(portView(widgetAt(t), reduced: reduced));
  expect(tester.takeException(), isNull, reason: 'painting t = $t');
}

Future<ui.Image> _frameImage(WidgetTester tester, double pixelRatio) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(_frameKey));
  return (await tester.runAsync(() => boundary.toImage(pixelRatio: pixelRatio)))!;
}

/// The RGBA pixels of the current frame at 1 px per point; compare two with `equals`.
Future<Uint8List> framePixels(WidgetTester tester) async {
  final image = await _frameImage(tester, 1);
  try {
    final rgba = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    return rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes);
  } finally {
    image.dispose();
  }
}

/// The loop test: the frame at [loop] equals the frame at 0, the first frame is not blank, and
/// every time in [between] (default: the quarters) paints without an exception and differs from it.
Future<void> expectLoopCloses(
  WidgetTester tester, {
  required Widget Function(double t) widgetAt,
  required double loop,
  List<double>? between,
}) async {
  await pumpAt(tester, widgetAt, 0);
  final first = await framePixels(tester);
  expect(first.toSet().length, greaterThan(8), reason: 'the first frame is blank');
  for (final t in between ?? [loop / 4, loop / 2, loop * 3 / 4]) {
    await pumpAt(tester, widgetAt, t);
    expect(await framePixels(tester), isNot(equals(first)), reason: 't = $t looks like t = 0');
  }
  await pumpAt(tester, widgetAt, loop);
  expect(await framePixels(tester), equals(first), reason: 'the loop does not close');
}

bool _fontsLoaded = false;

/// Loads San Francisco as the system families, so text in a PNG looks like the phone's. Call it
/// (or `preparePort(systemFonts: true)`) before `pumpWidget`: text laid out earlier keeps the test font.
Future<void> loadSystemFonts(WidgetTester tester) async {
  if (_fontsLoaded) return;
  final file = File('/System/Library/Fonts/SFNS.ttf');
  if (!file.existsSync()) return; // not a Mac: the test font stays
  final bytes = ByteData.sublistView(file.readAsBytesSync());
  await tester.runAsync(() async {
    for (final family in const ['CupertinoSystemText', 'CupertinoSystemDisplay']) {
      await (FontLoader(family)..addFont(Future.value(bytes))).load();
    }
  });
  _fontsLoaded = true;
}

/// Writes the current frame as `<dir>/<name>.png` for a look by eye and returns the file. [dir]
/// defaults to `$PORT_PNG_DIR` or `build/port_png`. A temporary check: do not leave calls in a test.
Future<File> savePng(WidgetTester tester, String name, {String? dir, double pixelRatio = 2}) async {
  await loadSystemFonts(tester);
  final image = await _frameImage(tester, pixelRatio);
  try {
    final png = (await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.png)))!;
    final file = File('${dir ?? Platform.environment['PORT_PNG_DIR'] ?? 'build/port_png'}/$name.png');
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes));
    return file;
  } finally {
    image.dispose();
  }
}

/// The file name ends in `_test.dart`, so `flutter test` loads it as a suite: an empty one.
