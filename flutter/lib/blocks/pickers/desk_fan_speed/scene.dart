import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../shared/mesh3d.dart';
import 'motion.dart';

typedef _M = DfsMotion;

/// The 3D stage: the fan and its studio sweep from the Kotlin twin's fan.glb (glTF space and node names, as the
/// Swift USDZ keeps them), posed every frame from the controller's pose and drawn with the shared software
/// renderer. Filament's IBL + key + fill become a hemisphere ambient, a warm key and a cool fill.
class DfsStage {
  DfsStage(this.mesh) : scene = MeshScene(mesh) {
    // the studio sweep and the brass as pale and soft as Filament's tone curve leaves them in the Swift video
    scene
      ..setMaterialColor('SweepMat', const Color(0xFFE4EAF8))
      ..setMaterialColor('BladeBrass', const Color(0xFFE0D4C8));
  }

  static const String asset =
      'lib/blocks/pickers/desk_fan_speed/assets/fan.glb';

  final Mesh3D mesh;
  final MeshScene scene;

  final camera = MeshCamera(
    targetX: _M.target[0],
    targetY: _M.target[1],
    targetZ: _M.target[2],
    near: _M.near,
    far: _M.far,
  );

  /// Key 5400 K along (-0.4, -0.8, -0.45), fill 7000 K along (0.7, -0.3, -0.6), the studio IBL as sky/ground.
  final lighting = MeshLighting(
    keyDirX: -.4,
    keyDirY: -.8,
    keyDirZ: -.45,
    keyColor: const Color(0xFFFFF6EE),
    keyIntensity: 1.0,
    fillDirX: .7,
    fillDirY: -.3,
    fillDirZ: -.6,
    fillColor: const Color(0xFFEEF1FF),
    fillIntensity: .3,
    skyColor: const Color(0xFFEEEFF0),
    groundColor: const Color(0xFF8A847A),
    ambientIntensity: .62,
    rimColor: const Color(0xFFFFFFFF),
    rimIntensity: .2,
    specularIntensity: .95,
    exposure: .9,
  )..textureGain = 1.0;

  final _head = Matrix4.identity();
  final _blades = Matrix4.identity();
  final _keys = List.generate(4, (_) => Matrix4.identity());
  final _eye = [0.0, 0.0, 0.0];
  double _blurShown = -1;

  /// Poses the model for [pose] and draws it into [viewport].
  void paint(Canvas canvas, Rect viewport, DfsPose pose) {
    final aspect = viewport.width / math.max(1, viewport.height);
    _M.eye(pose.speed, _eye);
    camera
      ..eyeX = _eye[0]
      ..eyeY = _eye[1]
      ..eyeZ = _eye[2]
      ..fovYDegrees = 2 * math.atan(_M.tanHalfFovY(aspect)) * 180 / math.pi;

    final hp = _M.headPivot, bp = _M.bladesPivot;
    _head
      ..setIdentity()
      ..setTranslationRaw(hp[0], hp[1], hp[2])
      ..rotateY(pose.yaw * math.pi / 180);
    scene.setNodeTransform('Head', _head);
    // clockwise for the viewer is a negative turn about z; only the fraction matters
    final frac = pose.turns - pose.turns.floorToDouble();
    _blades
      ..setIdentity()
      ..setTranslationRaw(bp[0], bp[1], bp[2])
      ..rotateZ(-frac * 2 * math.pi);
    scene.setNodeTransform('Blades', _blades);
    for (var i = 0; i < 4; i++) {
      _keys[i]
        ..setIdentity()
        ..setTranslationRaw(
          _M.keyX[i],
          _M.keyY - pose.keys[i] * _M.keyTravel,
          _M.keyZ,
        );
      scene.setNodeTransform('Key$i', _keys[i]);
    }
    final b = _M.blurAt(pose.speed);
    if ((b - _blurShown).abs() > .004 || (b == 0 && _blurShown != 0)) {
      _blurShown = b;
      scene.setNodeVisible('BladeBlur', b > .001);
      scene.setMaterialColor('BladeBlurMat', Color.fromRGBO(255, 255, 255, b));
    }
    MeshPainter.paint(canvas, viewport, scene, camera, lighting);
  }
}
