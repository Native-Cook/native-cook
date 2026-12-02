import 'dart:io' show Directory, File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'gallery/gallery_screen.dart';
import 'gallery/perf_tour.dart';
import 'gallery/registry.dart';

// The block to open: a build-time define, the launch environment, or the file
// tmp/native_cook_block.txt in the app's data container (what flutter-port/tools/simcheck.sh
// writes; on Android files/native_cook_block.txt, from emucheck.sh), so one build can open every block.
const _definedBlock = String.fromEnvironment('NATIVE_COOK_BLOCK');
// A frame-cost run over every block (gallery/perf_tour.dart).
const _perfTour = bool.fromEnvironment('NC_PERF_TOUR');
const _perfFrom = int.fromEnvironment('NC_PERF_FROM');
// Comma-separated slugs to limit the run to (empty: every block).
const _perfOnly = String.fromEnvironment('NC_PERF_ONLY');
final _requestedBlock = _definedBlock.isNotEmpty
    ? _definedBlock
    : _launchBlock();

String _launchBlock() {
  if (kIsWeb) return '';
  final env = Platform.environment;
  final fromEnv = env['NATIVE_COOK_BLOCK'] ?? '';
  if (fromEnv.isNotEmpty) return fromEnv;
  try {
    final dirs = [
      Directory.systemTemp.path,
      '${env['HOME']}/tmp',
      '${env['HOME']}/Documents',
    ];
    if (Platform.isAndroid) {
      // The package name, for the app's own files directory (written with adb run-as).
      final package = File(
        '/proc/self/cmdline',
      ).readAsStringSync().split('\u0000').first;
      dirs.add('/data/data/$package/files');
    }
    for (final dir in dirs) {
      final file = File('$dir/native_cook_block.txt');
      if (file.existsSync()) return file.readAsStringSync().trim();
    }
    return '';
  } catch (_) {
    return '';
  }
}

void main() => runApp(const NativeCookFree());

class NativeCookFree extends StatelessWidget {
  const NativeCookFree({super.key});

  @override
  Widget build(BuildContext context) {
    final initial = blockRegistry.where(
      (block) => block.slug == _requestedBlock,
    );
    return WidgetsApp(
      title: 'Native Cook',
      debugShowCheckedModeBanner: false,
      color: GalleryColors.background,
      textStyle: const TextStyle(color: GalleryColors.text, fontSize: 16),
      pageRouteBuilder: galleryRoute,
      // A requested block opens on its own, with no gallery under it (the check scripts rely on it).
      home: _perfTour
          ? PerfTour(
              blocks: _perfOnly.isEmpty
                  ? blockRegistry
                  : [for (final b in blockRegistry) if (_perfOnly.split(',').contains(b.slug)) b],
              from: _perfFrom)
          : initial.isEmpty
          ? const GalleryScreen(tier: 'Free')
          : initial.first.demo(),
    );
  }
}
