// Structure and speed checks for the shared software 3D renderer (lib/shared/mesh3d.dart).
// Set MESH3D_OUT=<dir> to also write a PNG per model (two views) for a visual check.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:native_cook_free_flutter/shared/mesh3d.dart';

// Models are read from the worktree's Kotlin assets (not bundled): paths are from the worktree root.
File _model(String rel) => File('../../$rel');

class _Model {
  const _Model(this.name, this.path, this.triangles);
  final String name, path;
  final int triangles;
}

const _models = <_Model>[
  _Model('ring', 'pro/kotlin/app/src/main/assets/ring-box-reveal/ring.glb', 27980),
  _Model('chess', 'pro/kotlin/app/src/main/assets/chessreplayorbit/chessreplayorbit_chess.glb', 183388),
  _Model('hero', 'pro/kotlin/app/src/main/assets/heroxpforge/heroxpforge_party.glb', 93594),
  _Model('terrain', 'pro/kotlin/app/src/main/assets/summit-trail-flyover/terrain.glb', 102146),
];

Future<(ui.Image, List<double>)> _render(Mesh3D mesh, double yaw, {int frames = 6}) async {
  const size = 512.0;
  final b = mesh.bounds;
  final cx = (b[0] + b[3]) / 2, cy = (b[1] + b[4]) / 2, cz = (b[2] + b[5]) / 2;
  final r = 0.5 * math.sqrt(math.pow(b[3] - b[0], 2) + math.pow(b[4] - b[1], 2) + math.pow(b[5] - b[2], 2));
  final scene = MeshScene(mesh)..root = (Matrix4.rotationY(yaw)..translateByDouble(-cx, -cy, -cz, 1));
  final dist = r / math.sin(35 * math.pi / 360) * 1.05;
  final cam = MeshCamera(eyeX: 0, eyeY: dist * 0.45, eyeZ: dist * 0.9, near: dist * 0.01, far: dist * 10);
  final light = MeshLighting();
  final times = <double>[];
  ui.Picture? last;
  for (var f = 0; f < frames; f++) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    canvas.drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = const Color(0xFFEDEBE6));
    final sw = Stopwatch()..start();
    MeshPainter.paint(canvas, const Rect.fromLTWH(0, 0, size, size), scene, cam, light);
    sw.stop();
    times.add(sw.elapsedMicroseconds / 1000);
    last?.dispose();
    last = rec.endRecording();
  }
  final img = await last!.toImage(size.toInt(), size.toInt());
  last.dispose();
  return (img, times);
}

void main() {
  for (final m in _models) {
    testWidgets('mesh3d ${m.name}: loads, paints, timing', (tester) async {
      final file = _model(m.path);
      if (!file.existsSync()) {
        markTestSkipped('missing ${file.path}');
        return;
      }
      await tester.runAsync(() async {
        final sw = Stopwatch()..start();
        final mesh = await Mesh3D.fromBytes(file.readAsBytesSync(), cacheKey: 'test:${m.name}');
        final loadMs = sw.elapsedMilliseconds;
        expect(mesh.triangleCount, m.triangles);
        expect(mesh.nodeNames, isNotEmpty);
        expect(MeshPainter.ready(mesh), isTrue);
        expect(Mesh3D.cached('test:${m.name}'), same(mesh));
        final b = mesh.bounds;
        expect(b[3] >= b[0] && b[4] >= b[1] && b[5] >= b[2], isTrue);
        final out = Platform.environment['MESH3D_OUT'];
        for (final yaw in <double>[0.6, 2.6]) {
          final (img, times) = await _render(mesh, yaw);
          final steady = times.sublist(2)..sort();
          // ignore: avoid_print
          print('mesh3d ${m.name} yaw $yaw: load ${loadMs}ms, first paint ${times.first.toStringAsFixed(1)}ms, '
              'median paint ${steady[steady.length ~/ 2].toStringAsFixed(1)}ms, '
              'drawn ${MeshPainter.lastTriangleCount(mesh)}/${mesh.triangleCount} tris, '
              '${MeshPainter.lastDrawCalls(mesh)} draw calls (JIT, flutter test)');
          expect(MeshPainter.lastTriangleCount(mesh), greaterThan(0));
          if (out != null) {
            final png = await img.toByteData(format: ui.ImageByteFormat.png);
            Directory(out).createSync(recursive: true);
            File('$out/${m.name}_${yaw.toStringAsFixed(1)}.png').writeAsBytesSync(png!.buffer.asUint8List());
          }
          img.dispose();
        }
      });
    });
  }

  testWidgets('mesh3d scene API: nodes, visibility, morph, projection', (tester) async {
    final file = _model('pro/kotlin/app/src/main/assets/heroxpforge/heroxpforge_party.glb');
    if (!file.existsSync()) {
      markTestSkipped('missing ${file.path}');
      return;
    }
    await tester.runAsync(() async {
      final mesh = await Mesh3D.fromBytes(file.readAsBytesSync());
      final morphNode = mesh.meshNodeNames.firstWhere((n) => mesh.morphTargetCount(n) > 0);
      expect(mesh.morphTargetNames(morphNode), isNotEmpty);
      final scene = MeshScene(mesh);
      scene.setMorphWeights(morphNode, <double>[0.5]);
      final rest = scene.restTransform(mesh.nodeNames.first);
      scene.setNodeTransform(mesh.nodeNames.first, rest.clone()..rotateY(0.3));
      scene.resetNodeTransform(mesh.nodeNames.first);
      scene.setNodeVisible(mesh.nodeNames.first, false);
      scene.setMaterialColor(mesh.materialNames.first, const Color(0x80FF0000));
      scene.setMaterialEmissive(mesh.materialNames.first, const Color(0xFF00FF00));
      final cam = MeshCamera(eyeZ: 10);
      final p = scene.projectNode(mesh.nodeNames.last, cam, const Rect.fromLTWH(0, 0, 400, 400));
      expect(p.dx.isFinite && p.dy.isFinite, isTrue);
      final rec = ui.PictureRecorder();
      MeshPainter.paint(Canvas(rec), const Rect.fromLTWH(0, 0, 400, 400), scene, cam, MeshLighting());
      rec.endRecording().dispose();
    });
  });

  testWidgets('mesh3d material swaps: variants, node material, linear overrides', (tester) async {
    final file = _model('pro/kotlin/app/src/main/assets/sneakercolorwaystudio/sneakercolorwaystudio_shoe.glb');
    if (!file.existsSync()) {
      markTestSkipped('missing ${file.path}');
      return;
    }
    await tester.runAsync(() async {
      final mesh = await Mesh3D.fromBytes(file.readAsBytesSync());
      expect(mesh.variantNames, <String>['midnight', 'beach', 'street']);
      expect(mesh.nodeNames, contains('Slice00'));
      final scene = MeshScene(mesh)..setVariant('beach');
      scene.setNodeMaterial('Slice00', 'phong1SG.002');
      scene.setMaterialBaseColor(mesh.materialNames.first, 1.8, 0.5, 0.2);
      scene.setMaterialEmissiveLinear(mesh.materialNames.first, 3, 3, 3);
      scene.setMaterialRoughness(mesh.materialNames.first, 0.2);
      final cam = MeshCamera(eyeZ: 2);
      final rec = ui.PictureRecorder();
      MeshPainter.paint(Canvas(rec), const Rect.fromLTWH(0, 0, 300, 300), scene, cam, MeshLighting());
      rec.endRecording().dispose();
      expect(MeshPainter.lastTriangleCount(mesh), greaterThan(0));
      scene.setVariant(null);
      scene.setNodeMaterial('Slice00', null);
    });
  });
}
