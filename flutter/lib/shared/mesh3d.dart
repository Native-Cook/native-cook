// Software 3D for blocks whose Swift/Kotlin twins draw a real mesh (SceneKit USDZ, Filament GLB).
//
// CONTRACT (fixed — block ports code against these signatures):
//   final mesh = await Mesh3D.load('lib/blocks/cards/ring_box_reveal/assets/ring.glb');
//   final scene = MeshScene(mesh);                 // per-frame inputs, mutable, reused every frame
//   scene.root = Matrix4.rotationY(a);             // whole-model transform (model space -> world)
//   scene.setNodeTransform('Lid', Matrix4...);     // replaces that node's local transform
//   scene.setNodeVisible('Box', false);            // hides the node and its children
//   scene.setMorphWeights('Body', [0.3, 0, ...]);  // glTF morph targets, by mesh-node name
//   scene.setMaterialColor('Leather', color);      // multiplies the base colour (variants, tints)
//   scene.setMaterialEmissive('Glow', color);
//   MeshPainter.paint(canvas, viewport, scene, camera, lighting);
//
// The GLB is parsed in Dart (positions, normals (smooth ones computed when missing), uv0/uv1, vertex
// colours, indices, node hierarchy with TRS/matrix, materials: baseColorFactor, baseColorTexture
// (+KHR_texture_transform), metallic/roughness factors, emissive (+strength), alpha mode, double sided,
// unlit, clearcoat/specular as a stronger highlight, morph targets incl. sparse accessors). Skins and
// animations are ignored (ports drive nodes themselves). Normal/occlusion/metal-rough maps are ignored.
//
// Vertices that repeat in every attribute are merged at load (lossless; exporters split many).
// Drawing is Canvas.drawVertices: near-plane clipping, frustum culling (whole instances by their bounding
// sphere, then triangles) and back-face culling, every triangle of
// the frame sorted back to front (two-pass radix sort on a quantised view depth; blended materials after
// opaque ones), per-vertex lighting in view space (hemisphere ambient + key + fill Lambert + normalised
// Blinn-Phong + a hemisphere "environment" reflection with Schlick Fresnel + rim, exposure, ACES-like
// tone map or Filament's ACES legacy (MeshLighting.filamentAces), sRGB encode through a LUT; a textured
// vertex is tone mapped at the colour of the texture around it, and a metal-rough map gives each vertex its
// own metalness and roughness, both sampled once at load: see _Scratch.texM, _Prim.key). Consecutive triangles of the
// sorted list that share a texture are one drawVertices (ImageShader, BlendMode.modulate with the lit
// vertex colours); untextured runs draw the vertex colours alone (modulate with an opaque white paint).
// No z-buffer: the sort is the depth test, so interpenetrating triangles can show the wrong one in front
// at their crossing (MeshScene.setMaterialDepthBias settles a part laid into another).
//
// Textures are decoded during load, so a mesh returned by load/fromBytes is ready to draw.

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart' show rootBundle;

/// A parsed glTF binary. Load once (cached per asset key), share between frames.
class Mesh3D {
  Mesh3D._();

  static final Map<String, Future<Mesh3D>> _loading = <String, Future<Mesh3D>>{};
  static final Map<String, Mesh3D> _cache = <String, Mesh3D>{};

  /// Loads and caches a `.glb` bundled as a Flutter asset (the key as in pubspec).
  static Future<Mesh3D> load(String assetKey) {
    final hit = _cache[assetKey];
    if (hit != null) return Future<Mesh3D>.value(hit);
    return _loading.putIfAbsent(assetKey, () async {
      try {
        final data = await rootBundle.load(assetKey);
        final mesh = await _parse(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
        _cache[assetKey] = mesh;
        return mesh;
      } finally {
        _loading.remove(assetKey);
      }
    });
  }

  /// Parses a `.glb` held in memory (tests read the file from disk). With [cacheKey] the result is
  /// also returned by [cached] / [load] for that key.
  static Future<Mesh3D> fromBytes(Uint8List bytes, {String? cacheKey}) async {
    if (cacheKey != null) {
      final hit = _cache[cacheKey];
      if (hit != null) return hit;
    }
    final mesh = await _parse(bytes);
    if (cacheKey != null) _cache[cacheKey] = mesh;
    return mesh;
  }

  /// The already-loaded mesh for [assetKey], or null (paint nothing until it arrives).
  static Mesh3D? cached(String assetKey) => _cache[assetKey];

  /// Names of all nodes, in glTF order (unnamed nodes are `node<i>`).
  List<String> get nodeNames => _nodeNames;

  /// Names of all materials, in glTF order (unnamed are `material<i>`).
  List<String> get materialNames => _matNames;

  /// Names of the morph targets of the mesh on [nodeName] (from `extras.targetNames`), or empty.
  List<String> morphTargetNames(String nodeName) {
    final ids = _nodeIndex[nodeName];
    if (ids == null) return const <String>[];
    final mi = _nodeMesh[ids.first];
    if (mi < 0) return const <String>[];
    return _meshes[mi].targetNames;
  }

  /// Axis-aligned bounds of the whole model in model space at rest: [minX,minY,minZ,maxX,maxY,maxZ].
  Float64List get bounds => _bounds;

  /// Total triangle count (every node instance of a mesh counts).
  int get triangleCount => _triangleCount;

  /// KHR_materials_variants names, in file order (empty when the file has none) (addition).
  List<String> get variantNames => _variantNames;

  // ---- extra public read-outs (additions to the contract) ----

  /// Number of morph targets of the mesh on [nodeName] (0 when none).
  int morphTargetCount(String nodeName) {
    final ids = _nodeIndex[nodeName];
    if (ids == null) return 0;
    final mi = _nodeMesh[ids.first];
    return mi < 0 ? 0 : _meshes[mi].targetCount;
  }

  /// Names of the nodes that carry a mesh, in glTF order.
  List<String> get meshNodeNames => <String>[
        for (var i = 0; i < _nodeNames.length; i++)
          if (_nodeMesh[i] >= 0) _nodeNames[i],
      ];

  /// The node's parent's name, or null for a scene root / unknown node.
  String? parentOf(String nodeName) {
    final ids = _nodeIndex[nodeName];
    if (ids == null) return null;
    final p = _nodeParent[ids.first];
    return p >= 0 ? _nodeNames[p] : null;
  }

  /// Names of the materials used by the mesh on [nodeName] (empty when it has no mesh).
  List<String> materialsOf(String nodeName) {
    final ids = _nodeIndex[nodeName];
    if (ids == null) return const <String>[];
    final mi = _nodeMesh[ids.first];
    if (mi < 0) return const <String>[];
    final out = <String>[];
    for (final p in _meshes[mi].prims) {
      if (p.material < _matNames.length) {
        final n = _matNames[p.material];
        if (!out.contains(n)) out.add(n);
      }
    }
    return out;
  }

  /// Axis-aligned bounds of one node's subtree at rest, in model space (null when it holds no mesh).
  Float64List? nodeBounds(String nodeName) {
    final ids = _nodeIndex[nodeName];
    if (ids == null) return null;
    final b = _emptyBounds();
    var any = false;
    for (var i = 0; i < _instNode.length; i++) {
      var n = _instNode[i];
      var inside = false;
      while (n >= 0) {
        if (ids.contains(n)) {
          inside = true;
          break;
        }
        n = _nodeParent[n];
      }
      if (!inside) continue;
      any = true;
      _growBounds(b, _prims[_instPrim[i]].pos, _restGlobal, _instNode[i] * 16);
    }
    return any ? b : null;
  }

  // ---- data ----
  late final List<String> _nodeNames;
  late final Map<String, List<int>> _nodeIndex;
  late final Int32List _nodeParent; // -1 scene root, -2 not in the scene
  late final Int32List _order; // scene nodes, parents first
  late final Float64List _rest; // 16 per node, column major
  late final Float64List _restGlobal;
  late final Int32List _nodeMesh;
  late final List<Float32List?> _nodeWeights; // node.weights ?? mesh.weights
  late final List<String> _matNames;
  late final List<String> _variantNames;
  late final Map<String, int> _matIndex;
  late final List<_Mat> _mats; // + one default material at the end
  late final List<_MeshDef> _meshes;
  late final List<_Prim> _prims;
  late final List<_Tex> _texs; // growable: the atlas is appended
  // Instances (node x primitive), in scene order.
  late final Int32List _instNode, _instPrim, _instVOff;
  // Ordering planes (see paint): instance, skip-own-instance flag, local point + normal, size.
  late final Int32List _plInst;
  late final Uint8List _plSkipSelf;
  late final Float64List _plLocal; // px, py, pz, nx, ny, nz
  late final Float64List _plSize;
  late final int _vertexCount;
  late final int _triangleCount;
  late final Float32List _uvPix; // 2 per instance vertex, in texture pixels
  late final Float64List _bounds;
  _Scratch? _scratch;
  bool _ready = false;
  bool _drawsTextures = false;
  Float32List? _emUv; // emissive-pass coordinates per instance vertex (emissive map pixels)

  static Float64List _emptyBounds() => Float64List(6)
    ..[0] = double.infinity
    ..[1] = double.infinity
    ..[2] = double.infinity
    ..[3] = -double.infinity
    ..[4] = -double.infinity
    ..[5] = -double.infinity;

  static void _growBounds(Float64List b, Float32List pos, Float64List mats, int o) {
    final m0 = mats[o], m1 = mats[o + 1], m2 = mats[o + 2];
    final m4 = mats[o + 4], m5 = mats[o + 5], m6 = mats[o + 6];
    final m8 = mats[o + 8], m9 = mats[o + 9], m10 = mats[o + 10];
    final m12 = mats[o + 12], m13 = mats[o + 13], m14 = mats[o + 14];
    for (var i = 0; i < pos.length; i += 3) {
      final x = pos[i], y = pos[i + 1], z = pos[i + 2];
      final wx = m0 * x + m4 * y + m8 * z + m12;
      final wy = m1 * x + m5 * y + m9 * z + m13;
      final wz = m2 * x + m6 * y + m10 * z + m14;
      if (wx < b[0]) b[0] = wx;
      if (wy < b[1]) b[1] = wy;
      if (wz < b[2]) b[2] = wz;
      if (wx > b[3]) b[3] = wx;
      if (wy > b[4]) b[4] = wy;
      if (wz > b[5]) b[5] = wz;
    }
  }

  // ---------------------------------------------------------------- parsing

  static Future<Mesh3D> _parse(Uint8List bytes) async {
    final bd = ByteData.sublistView(bytes);
    if (bytes.length < 20 || bd.getUint32(0, Endian.little) != 0x46546C67) {
      throw const FormatException('Mesh3D: not a GLB file');
    }
    var off = 12;
    Map<String, dynamic>? json;
    ByteData? bin;
    while (off + 8 <= bytes.length) {
      final len = bd.getUint32(off, Endian.little);
      final type = bd.getUint32(off + 4, Endian.little);
      final start = off + 8;
      final end = math.min(start + len, bytes.length);
      if (type == 0x4E4F534A) {
        json = jsonDecode(utf8.decode(Uint8List.sublistView(bytes, start, end))) as Map<String, dynamic>;
      } else if (type == 0x004E4942) {
        bin = ByteData.sublistView(bytes, start, end);
      }
      off = start + ((len + 3) & ~3);
    }
    if (json == null) throw const FormatException('Mesh3D: GLB without JSON chunk');
    final r = _Reader(json, bin ?? ByteData(0));
    final m = Mesh3D._();
    await m._build(r, json);
    return m;
  }

  Future<void> _build(_Reader r, Map<String, dynamic> j) async {
    final nodes = (j['nodes'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final meshesJ = (j['meshes'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final matsJ = (j['materials'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final n = nodes.length;

    // Nodes.
    _nodeNames = <String>[for (var i = 0; i < n; i++) (nodes[i]['name'] as String?) ?? 'node$i'];
    _nodeIndex = <String, List<int>>{};
    for (var i = 0; i < n; i++) {
      (_nodeIndex[_nodeNames[i]] ??= <int>[]).add(i);
    }
    _rest = Float64List(16 * n);
    _nodeMesh = Int32List(n)..fillRange(0, n, -1);
    final parent = Int32List(n)..fillRange(0, n, -2);
    for (var i = 0; i < n; i++) {
      final nd = nodes[i];
      final o = i * 16;
      final mat = nd['matrix'] as List?;
      if (mat != null && mat.length == 16) {
        for (var k = 0; k < 16; k++) {
          _rest[o + k] = _d(mat[k]);
        }
      } else {
        final t = (nd['translation'] as List?) ?? const <num>[0, 0, 0];
        final q = (nd['rotation'] as List?) ?? const <num>[0, 0, 0, 1];
        final s = (nd['scale'] as List?) ?? const <num>[1, 1, 1];
        _trs(_rest, o, _d(t[0]), _d(t[1]), _d(t[2]), _d(q[0]), _d(q[1]), _d(q[2]), _d(q[3]), _d(s[0]), _d(s[1]),
            _d(s[2]));
      }
      final mi = nd['mesh'];
      if (mi is int && mi >= 0 && mi < meshesJ.length) _nodeMesh[i] = mi;
    }
    final hasParent = Uint8List(n);
    for (var i = 0; i < n; i++) {
      final ch = nodes[i]['children'] as List?;
      if (ch == null) continue;
      for (final c in ch) {
        if (c is int && c >= 0 && c < n) hasParent[c] = 1;
      }
    }
    List<int> roots;
    final scenes = (j['scenes'] as List?)?.cast<Map<String, dynamic>>();
    if (scenes != null && scenes.isNotEmpty) {
      var si = (j['scene'] as int?) ?? 0;
      if (si < 0 || si >= scenes.length) si = 0;
      roots = ((scenes[si]['nodes'] as List?) ?? const <dynamic>[])
          .whereType<int>()
          .where((e) => e >= 0 && e < n)
          .toList();
    } else {
      roots = <int>[for (var i = 0; i < n; i++) if (hasParent[i] == 0) i];
    }
    final order = <int>[];
    final seen = Uint8List(n);
    void visit(int i, int p) {
      if (seen[i] != 0) return;
      seen[i] = 1;
      parent[i] = p;
      order.add(i);
      final ch = nodes[i]['children'] as List?;
      if (ch != null) {
        for (final c in ch) {
          if (c is int && c >= 0 && c < n) visit(c, i);
        }
      }
    }

    for (final rt in roots) {
      visit(rt, -1);
    }
    _nodeParent = parent;
    _order = Int32List.fromList(order);
    _restGlobal = Float64List(16 * n);
    for (final i in order) {
      final p = parent[i];
      if (p < 0) {
        _restGlobal.setRange(i * 16, i * 16 + 16, _rest, i * 16);
      } else {
        _mul(_restGlobal, i * 16, _restGlobal, p * 16, _rest, i * 16);
      }
    }

    _variantNames = <String>[
      for (final v in (((j['extensions'] as Map?)?['KHR_materials_variants'] as Map?)?['variants'] as List?) ??
          const <dynamic>[])
        (v is Map ? v['name'] as String? : null) ?? 'variant',
    ];
    // Materials.
    _matNames = <String>[for (var i = 0; i < matsJ.length; i++) (matsJ[i]['name'] as String?) ?? 'material$i'];
    _matIndex = <String, int>{};
    for (var i = 0; i < _matNames.length; i++) {
      _matIndex.putIfAbsent(_matNames[i], () => i);
    }
    final texJ = (j['textures'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final samplersJ = (j['samplers'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final imagesJ = (j['images'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];
    final texSlot = <int, int>{}; // glTF texture index -> _texs index
    final texList = <_TexRef>[];
    int useTexture(Map<String, dynamic>? info) {
      if (info == null) return -1;
      final ti = info['index'];
      if (ti is! int || ti < 0 || ti >= texJ.length) return -1;
      return texSlot.putIfAbsent(ti, () {
        final t = texJ[ti];
        Object? src = t['source'];
        final ext = t['extensions'] as Map<String, dynamic>?;
        if (src is! int && ext != null) {
          for (final e in ext.values) {
            if (e is Map && e['source'] is int) src = e['source'];
          }
        }
        final s = t['sampler'];
        final smp = (s is int && s >= 0 && s < samplersJ.length) ? samplersJ[s] : const <String, dynamic>{};
        texList.add(_TexRef(src is int ? src : -1, (smp['wrapS'] as int?) ?? 10497, (smp['wrapT'] as int?) ?? 10497));
        return texList.length - 1;
      });
    }

    _mats = <_Mat>[];
    for (var i = 0; i < matsJ.length; i++) {
      final mj = matsJ[i];
      final mt = _Mat();
      final pbr = (mj['pbrMetallicRoughness'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
      final bc = pbr['baseColorFactor'] as List?;
      if (bc != null && bc.length >= 4) {
        mt.r = _d(bc[0]);
        mt.g = _d(bc[1]);
        mt.b = _d(bc[2]);
        mt.a = _d(bc[3]);
      }
      mt.metallic = _d(pbr['metallicFactor'] ?? 1.0).clamp(0.0, 1.0);
      mt.roughness = _d(pbr['roughnessFactor'] ?? 1.0).clamp(0.0, 1.0);
      final em = mj['emissiveFactor'] as List?;
      if (em != null && em.length >= 3) {
        mt.er = _d(em[0]);
        mt.eg = _d(em[1]);
        mt.eb = _d(em[2]);
      }
      final ext = (mj['extensions'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
      final strength = ext['KHR_materials_emissive_strength'] as Map<String, dynamic>?;
      if (strength != null) {
        final s = _d(strength['emissiveStrength'] ?? 1.0);
        mt.er *= s;
        mt.eg *= s;
        mt.eb *= s;
      }
      if (ext.containsKey('KHR_materials_unlit')) mt.unlit = true;
      final cc = ext['KHR_materials_clearcoat'] as Map<String, dynamic>?;
      if (cc != null) {
        mt.clearcoat = _d(cc['clearcoatFactor'] ?? 0.0);
        mt.clearcoatRoughness = _d(cc['clearcoatRoughnessFactor'] ?? 0.0);
      }
      final sp = ext['KHR_materials_specular'] as Map<String, dynamic>?;
      if (sp != null) {
        var f = _d(sp['specularFactor'] ?? 1.0);
        final scf = sp['specularColorFactor'] as List?;
        if (scf != null && scf.length >= 3) f *= (_d(scf[0]) + _d(scf[1]) + _d(scf[2])) / 3;
        mt.specBoost = 1 + f * 0.5;
      }
      final am = mj['alphaMode'] as String?;
      mt.blend = am == 'BLEND';
      mt.mask = am == 'MASK';
      mt.cutoff = _d(mj['alphaCutoff'] ?? 0.5);
      mt.doubleSided = mj['doubleSided'] == true;
      var texInfo = pbr['baseColorTexture'] as Map<String, dynamic>?;
      if (texInfo == null && mj['emissiveTexture'] != null && (mt.er + mt.eg + mt.eb) > 0) {
        // No base texture but an emissive one: the emissive map is drawn in the sorted stream (so it is
        // hidden by what is in front of it) and modulates the lit base colour plus the emission.
        texInfo = mj['emissiveTexture'] as Map<String, dynamic>;
        mt.emissiveTextured = true;
      }
      mt.tex = useTexture(texInfo);
      // (Blended materials keep the factor on the vertex colours: their emission must fade with alpha.)
      if (!mt.emissiveTextured && !mt.blend && mj['emissiveTexture'] is Map && (mt.er + mt.eg + mt.eb) > 0) {
        mt.emTex = useTexture(mj['emissiveTexture'] as Map<String, dynamic>);
      }
      final mr = pbr['metallicRoughnessTexture'] as Map<String, dynamic>?;
      final mri = mr?['index'];
      if (mri is int && mri >= 0 && mri < texJ.length && texJ[mri]['source'] is int) {
        mt.mrImage = texJ[mri]['source'] as int;
      }
      if (texInfo != null) {
        mt.texCoord = (texInfo['texCoord'] as int?) ?? 0;
        final tt =
            (texInfo['extensions'] as Map<String, dynamic>?)?['KHR_texture_transform'] as Map<String, dynamic>?;
        if (tt != null) {
          final o = tt['offset'] as List?;
          final s = tt['scale'] as List?;
          mt.ttOffU = o != null ? _d(o[0]) : 0;
          mt.ttOffV = o != null ? _d(o[1]) : 0;
          mt.ttScaleU = s != null ? _d(s[0]) : 1;
          mt.ttScaleV = s != null ? _d(s[1]) : 1;
          mt.ttRot = _d(tt['rotation'] ?? 0.0);
          if (tt['texCoord'] is int) mt.texCoord = tt['texCoord'] as int;
          mt.hasTT = true;
        }
      }
      _mats.add(mt);
    }
    _mats.add(_Mat()
      ..metallic = 0
      ..roughness = 0.6); // default material

    // Meshes.
    _meshes = <_MeshDef>[];
    _prims = <_Prim>[];
    for (var mi = 0; mi < meshesJ.length; mi++) {
      final mj = meshesJ[mi];
      final def = _MeshDef();
      final names = ((mj['extras'] as Map?)?['targetNames'] as List?)?.map((e) => '$e').toList();
      var tCount = 0;
      for (final pj in ((mj['primitives'] as List?) ?? const <dynamic>[]).cast<Map<String, dynamic>>()) {
        if (((pj['mode'] as int?) ?? 4) != 4) continue;
        final attrs = (pj['attributes'] as Map<String, dynamic>?) ?? const <String, dynamic>{};
        final pa = attrs['POSITION'];
        if (pa is! int) continue;
        final pos = r.floats(pa);
        final vc = pos.length ~/ 3;
        if (vc == 0) continue;
        Uint32List idx;
        final ia = pj['indices'];
        if (ia is int) {
          idx = r.indices(ia);
        } else {
          idx = Uint32List(vc - vc % 3);
          for (var k = 0; k < idx.length; k++) {
            idx[k] = k;
          }
        }
        var bad = false;
        for (var k = 0; k < idx.length; k++) {
          if (idx[k] >= vc) {
            bad = true;
            break;
          }
        }
        if (bad) idx = Uint32List.fromList(idx.where((e) => e < vc).toList());
        final tri = idx.length ~/ 3;
        if (idx.length != tri * 3) idx = Uint32List.sublistView(idx, 0, tri * 3);
        final na = attrs['NORMAL'];
        var nrm = na is int ? r.floats(na) : null;
        final hasNormals = nrm != null && nrm.length == pos.length;
        if (!hasNormals) nrm = _smoothNormals(pos, idx);
        final matI = pj['material'];
        final material = (matI is int && matI >= 0 && matI < matsJ.length) ? matI : _mats.length - 1;
        final tc = _mats[material].texCoord;
        final ua = attrs['TEXCOORD_$tc'] ?? attrs['TEXCOORD_0'];
        final ca = attrs['COLOR_0'];
        var uv = ua is int ? r.floats(ua) : null;
        if (uv != null && uv.length != vc * 2) uv = null;
        var col = ca is int ? r.colors(ca) : null;
        if (col != null && col.length != vc * 4) col = null;
        final tPos = <Float32List?>[], tNrm = <Float32List?>[];
        final targets = (pj['targets'] as List?)?.cast<Map<String, dynamic>>();
        if (targets != null && targets.isNotEmpty) {
          tCount = math.max(tCount, targets.length);
          for (final tj in targets) {
            final tp = tj['POSITION'];
            final tn = tj['NORMAL'];
            final dp = tp is int ? r.floats(tp) : null;
            final dn = tn is int ? r.floats(tn) : null;
            tPos.add(dp != null && dp.length == pos.length ? dp : null);
            tNrm.add(dn != null && dn.length == pos.length && hasNormals ? dn : null);
          }
        }
        final wd = _weld(pos, nrm, uv, col, tPos, tNrm, idx);
        final p = wd == null
            ? _Prim(pos, nrm, uv, col, idx, material)
            : (_Prim(wd.$1, wd.$2, wd.$3, wd.$4, idx, material)..analyzePos = pos);
        if (wd == null) {
          p.tPos.addAll(tPos);
          p.tNrm.addAll(tNrm);
        } else {
          p.tPos.addAll(wd.$5);
          p.tNrm.addAll(wd.$6);
        }
        final vm = ((pj['extensions'] as Map?)?['KHR_materials_variants'] as Map?)?['mappings'] as List?;
        if (vm != null) {
          for (final mp in vm) {
            if (mp is! Map) continue;
            final mat = mp['material'];
            if (mat is! int || mat < 0 || mat >= matsJ.length) continue;
            for (final vi in (mp['variants'] as List?) ?? const <dynamic>[]) {
              if (vi is int) p.variants[vi] = mat;
            }
          }
        }
        def.prims.add(p);
        p.index = _prims.length;
        _prims.add(p);
      }
      def.targetCount = tCount;
      def.targetNames = names ?? <String>[for (var t = 0; t < tCount; t++) 'target$t'];
      final w = mj['weights'] as List?;
      def.weights = Float32List(tCount);
      if (w != null) {
        for (var t = 0; t < tCount && t < w.length; t++) {
          def.weights[t] = _d(w[t]);
        }
      }
      _meshes.add(def);
    }
    _nodeWeights = List<Float32List?>.generate(n, (i) {
      final mi = _nodeMesh[i];
      if (mi < 0 || _meshes[mi].targetCount == 0) return null;
      final w = Float32List.fromList(_meshes[mi].weights);
      final nw = nodes[i]['weights'] as List?;
      if (nw != null) {
        for (var t = 0; t < w.length && t < nw.length; t++) {
          w[t] = _d(nw[t]);
        }
      }
      return w;
    });

    // Instances.
    final iNode = <int>[], iPrim = <int>[], iV = <int>[];
    var v = 0, t = 0;
    for (final ni in order) {
      final mi = _nodeMesh[ni];
      if (mi < 0) continue;
      for (final p in _meshes[mi].prims) {
        iNode.add(ni);
        iPrim.add(p.index);
        iV.add(v);
        v += p.vCount;
        t += p.idx.length ~/ 3;
      }
    }
    _instNode = Int32List.fromList(iNode);
    _instPrim = Int32List.fromList(iPrim);
    _instVOff = Int32List.fromList(iV);
    for (final p in _prims) {
      p.analyze();
    }

    _vertexCount = v;
    _triangleCount = t;

    // Bounds at rest.
    final b = _emptyBounds();
    for (var i = 0; i < _instNode.length; i++) {
      _growBounds(b, _prims[_instPrim[i]].pos, _restGlobal, _instNode[i] * 16);
    }
    if (_instNode.isEmpty) b.fillRange(0, 6, 0);
    _bounds = b;
    _buildPlanes(iNode, iPrim);

    // Textures: decode only the images the materials draw with.
    final decoded = <int, ui.Image>{};
    final dataOf = <int, Uint8List>{};
    for (final ref in texList) {
      final src = ref.image;
      if (src < 0 || src >= imagesJ.length || decoded.containsKey(src)) continue;
      final im = imagesJ[src];
      final bv = im['bufferView'];
      Uint8List? data;
      if (bv is int && bv >= 0 && bv < r.views.length) {
        data = r.view(bv);
      } else {
        final uri = im['uri'] as String?;
        if (uri != null && uri.startsWith('data:')) {
          final comma = uri.indexOf(',');
          if (comma > 0) data = base64Decode(uri.substring(comma + 1));
        }
      }
      if (data == null || data.isEmpty) continue;
      dataOf[src] = data;
      try {
        final codec = await ui.instantiateImageCodec(data);
        final frame = await codec.getNextFrame();
        codec.dispose();
        decoded[src] = frame.image;
      } catch (_) {
        // An image the platform cannot decode: that material draws untextured.
      }
    }
    // Metal-rough maps: no per-pixel lookups here, so their mean green (roughness) and blue (metalness)
    // scale the factors (a brushed metal whose factors are 1 and whose map says 0.3 is not matte).
    final mrMeans = <int, (double, double)>{};
    for (final mt in _mats) {
      final src = mt.mrImage;
      if (src < 0 || src >= imagesJ.length) continue;
      if (!mrMeans.containsKey(src)) {
        final bv = imagesJ[src]['bufferView'];
        var mean = (1.0, 1.0);
        if (bv is int && bv >= 0 && bv < r.views.length) {
          try {
            final codec = await ui.instantiateImageCodec(r.view(bv), targetWidth: 64, targetHeight: 64);
            final frame = await codec.getNextFrame();
            codec.dispose();
            final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
            frame.image.dispose();
            if (bytes != null) {
              var g = 0.0, b = 0.0;
              final n = bytes.lengthInBytes ~/ 4;
              for (var i = 0; i < n; i++) {
                g += bytes.getUint8(i * 4 + 1);
                b += bytes.getUint8(i * 4 + 2);
              }
              if (n > 0) mean = (g / n / 255, b / n / 255);
            }
          } catch (_) {}
        }
        mrMeans[src] = mean;
      }
      final (g, b) = mrMeans[src]!;
      mt.metalF = mt.metallic;
      mt.roughF = mt.roughness;
      mt.roughness *= g;
      mt.metallic *= b;
    }
    _texs = <_Tex>[for (final ref in texList) _Tex(decoded[ref.image], ref.wrapS, ref.wrapT)];
    // Mean linear luminance per base texture (see _Scratch.texM).
    final meanOf = <int, (double, double, double, double, double)>{};
    for (final mt in _mats) {
      if (mt.tex < 0) continue;
      final src = texList[mt.tex].image;
      final data = dataOf[src];
      if (data == null) continue;
      if (!meanOf.containsKey(src)) {
        var mean = 0.2, plain = 0.2;
        // The texture's mean colour relative to its mean luminance (1, 1, 1 for a grey texture).
        var hr = 1.0, hg = 1.0, hb = 1.0;
        try {
          final codec = await ui.instantiateImageCodec(data, targetWidth: 32, targetHeight: 32);
          final frame = await codec.getNextFrame();
          codec.dispose();
          final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
          frame.image.dispose();
          if (bytes != null && bytes.lengthInBytes >= 4) {
            var sum = 0.0, sr = 0.0, sg = 0.0, sb = 0.0;
            final n = bytes.lengthInBytes ~/ 4;
            final lum = Float64List(n);
            for (var i = 0; i < n; i++) {
              final r = _srgbToLinear(bytes.getUint8(i * 4) / 255);
              final g = _srgbToLinear(bytes.getUint8(i * 4 + 1) / 255);
              final b = _srgbToLinear(bytes.getUint8(i * 4 + 2) / 255);
              lum[i] = 0.2126 * r + 0.7152 * g + 0.0722 * b;
              sum += lum[i];
              sr += r;
              sg += g;
              sb += b;
            }
            if (sum > 0) {
              // Three quarters of the way from grey to the mean's hue: the full hue tone maps the
              // texture's main colour exactly but pushes its near-white texels (a belly, a label) to
              // a cyan or mint cast, since one multiplier per channel cannot follow the curve per texel.
              hr = math.pow(sr / sum, 0.75).toDouble();
              hg = math.pow(sg / sum, 0.75).toDouble();
              hb = math.pow(sb / sum, 0.75).toDouble();
            }
            plain = sum / n;
            lum.sort();
            // Between the mean and the bright end, so a dark texture with a bright spot (a sun on a
            // sleeve) is tone mapped where its highlights are, not blown out.
            mean = math.sqrt(sum / n * lum[(n * 0.9).floor().clamp(0, n - 1)]);
          }
        } catch (_) {}
        final mc = mean.clamp(0.04, 1.0);
        meanOf[src] = (
          mc,
          (mc * hr).clamp(0.02, 1.0),
          (mc * hg).clamp(0.02, 1.0),
          (mc * hb).clamp(0.02, 1.0),
          plain > 0.001 ? mc / plain : 1.0,
        );
      }
      final (mm, mr, mg, mb, ks) = meanOf[src]!;
      mt.texKeyScale = ks;
      mt.texMean = mm;
      mt.texMeanR = mr;
      mt.texMeanG = mg;
      mt.texMeanB = mb;
    }
    await _sampleLocal(texList, imagesJ, dataOf, r);
    for (final mt in _mats) {
      if (mt.tex >= 0 && _texs[mt.tex].image == null) mt.tex = -1;
      if (mt.emTex >= 0 && _texs[mt.emTex].image == null) mt.emTex = -1;
    }

    // Texture coordinates (after KHR_texture_transform), per instance vertex, and each texture's range.
    final nt = _texs.length;
    final uMin = Float64List(nt)..fillRange(0, nt, double.infinity);
    final vMin = Float64List(nt)..fillRange(0, nt, double.infinity);
    final uMax = Float64List(nt)..fillRange(0, nt, -double.infinity);
    final vMax = Float64List(nt)..fillRange(0, nt, -double.infinity);
    for (var i = 0; i < _instNode.length; i++) {
      final p = _prims[_instPrim[i]];
      final mt = _mats[p.material];
      final uv = p.uv;
      if (mt.tex < 0 || uv == null) continue;
      final c = math.cos(mt.ttRot), s = math.sin(mt.ttRot);
      final ti = mt.tex;
      for (var k = 0; k < p.vCount; k++) {
        var u = uv[k * 2], vv = uv[k * 2 + 1];
        if (mt.hasTT) {
          final su = u * mt.ttScaleU, sv = vv * mt.ttScaleV;
          u = c * su + s * sv + mt.ttOffU;
          vv = -s * su + c * sv + mt.ttOffV;
        }
        if (u < uMin[ti]) uMin[ti] = u;
        if (u > uMax[ti]) uMax[ti] = u;
        if (vv < vMin[ti]) vMin[ti] = vv;
        if (vv > vMax[ti]) vMax[ti] = vv;
      }
    }

    // Atlas: every texture whose coordinates stay inside 0..1 (no repeats) is packed, downscaled if
    // needed, into one image with a white tile for the untextured materials, so a whole mesh is usually
    // one drawVertices however its triangles interleave in depth. Repeating textures stay on their own.
    // A repeating texture whose coordinates span a few periods goes in as that many copies; a clamped
    // one is clamped in the lookup. Mirrored repeats outside 0..1 stay on their own image.
    final inAtlas = List<bool>.filled(nt, false);
    final u0 = Float64List(nt), v0 = Float64List(nt);
    final ru = Int32List(nt), rv = Int32List(nt);
    final clampU = List<bool>.filled(nt, false), clampV = List<bool>.filled(nt, false);
    const tol = 0.002;
    for (var t = 0; t < nt; t++) {
      if (_texs[t].image == null || uMin[t] == double.infinity) continue;
      final (okU, a0, na, cu) = _span(uMin[t], uMax[t], _texs[t].wrapS, tol);
      final (okV, b0, nb, cv) = _span(vMin[t], vMax[t], _texs[t].wrapT, tol);
      if (!okU || !okV || na * nb > 256) continue;
      inAtlas[t] = true;
      u0[t] = a0;
      v0[t] = b0;
      ru[t] = na;
      rv[t] = nb;
      clampU[t] = cu;
      clampV[t] = cv;
    }
    final slots = <int, Rect>{};
    var atlasTex = -1;
    final atlasIds = <int>[for (var t = 0; t < nt; t++) if (inAtlas[t]) t];
    final anyUntextured = _mats.any((mt) => mt.tex < 0);
    final single = atlasIds.length == 1 && !anyUntextured && nt == 1 && ru[atlasIds[0]] * rv[atlasIds[0]] == 1;
    if (atlasIds.isNotEmpty && !single) {
      final packed = _packAtlas(<(double, double)>[
        for (final t in atlasIds) (_texs[t].width * ru[t].toDouble(), _texs[t].height * rv[t].toDouble()),
      ]);
      if (packed != null) {
        final (w, h, rects, white) = packed;
        final rec = ui.PictureRecorder();
        final canvas = Canvas(rec);
        final paint = Paint()..filterQuality = FilterQuality.medium;
        canvas.drawRect(white.inflate(_gutter), Paint()..color = const Color(0xFFFFFFFF));
        for (var k = 0; k < atlasIds.length; k++) {
          final t = atlasIds[k];
          final img = _texs[t].image!;
          final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
          final r = rects[k];
          // Gutter: the whole tile stretched over the padded rect first, then the copies exactly.
          canvas.drawImageRect(img, src, r.inflate(_gutter), paint);
          final cw = r.width / ru[t], ch = r.height / rv[t];
          for (var a = 0; a < ru[t]; a++) {
            for (var b = 0; b < rv[t]; b++) {
              canvas.drawImageRect(img, src, Rect.fromLTWH(r.left + a * cw, r.top + b * ch, cw, ch), paint);
            }
          }
          slots[t] = r;
        }
        final pic = rec.endRecording();
        final atlas = await pic.toImage(w, h);
        pic.dispose();
        _texs.add(_Tex(atlas, 33071, 33071));
        atlasTex = _texs.length - 1;
        _whiteU = white.center.dx;
        _whiteV = white.center.dy;
      }
    }
    for (final mt in _mats) {
      if (mt.tex >= 0) {
        mt.drawTex = slots.containsKey(mt.tex) ? atlasTex : mt.tex;
      } else {
        mt.drawTex = atlasTex; // -1 without an atlas: vertex colours alone
      }
    }

    _atlasTex = atlasTex;
    _slots = slots;
    _u0 = u0;
    _v0 = v0;
    _ru = ru;
    _rv = rv;
    _clampU = clampU;
    _clampV = clampV;
    // Texture coordinates in the drawn image's pixels.
    _uvPix = Float32List(2 * _vertexCount);
    for (var i = 0; i < _instNode.length; i++) {
      _instUv(i, _prims[_instPrim[i]].material, _uvPix, _instVOff[i] * 2);
    }
    _drawsTextures = _mats.any((mt) => mt.drawTex >= 0);
    if (_mats.any((mt) => mt.emTex >= 0)) {
      final em = Float32List(2 * _vertexCount);
      for (var i = 0; i < _instNode.length; i++) {
        final p = _prims[_instPrim[i]];
        final mt = _mats[p.material];
        final uv = p.uv;
        if (mt.emTex < 0 || uv == null) continue;
        final tx = _texs[mt.emTex];
        final o = _instVOff[i] * 2;
        for (var k = 0; k < p.vCount; k++) {
          em[o + k * 2] = uv[k * 2] * tx.width;
          em[o + k * 2 + 1] = uv[k * 2 + 1] * tx.height;
        }
      }
      _emUv = em;
    }
    _ready = true;
  }

  /// Picks up to 15 ordering planes: flat parts (whole instances) and the planes of the largest
  /// triangles (floors, walls, big panels), scored by area at rest, near-duplicates dropped.
  void _buildPlanes(List<int> iNode, List<int> iPrim) {
    final cand = <(double, int, bool, double, double, double, double, double, double, double)>[];
    double colLen(int o, int c) =>
        math.sqrt(_restGlobal[o + c * 4] * _restGlobal[o + c * 4] +
            _restGlobal[o + c * 4 + 1] * _restGlobal[o + c * 4 + 1] +
            _restGlobal[o + c * 4 + 2] * _restGlobal[o + c * 4 + 2]);
    final diag = math.sqrt(math.pow(_bounds[3] - _bounds[0], 2) +
        math.pow(_bounds[4] - _bounds[1], 2) +
        math.pow(_bounds[5] - _bounds[2], 2));
    if (diag <= 0) {
      _plInst = Int32List(0);
      _plSkipSelf = Uint8List(0);
      _plLocal = Float64List(0);
      _plSize = Float64List(0);
      return;
    }
    final minArea = diag * diag * 0.004;
    for (var i = 0; i < iNode.length; i++) {
      final p = _prims[iPrim[i]];
      final o = iNode[i] * 16;
      final sc = math.max(colLen(o, 0), math.max(colLen(o, 1), colLen(o, 2)));
      if (p.planar) {
        final r = p.brad * sc;
        cand.add((r * r * 2, i, true, p.bcx, p.bcy, p.bcz, p.pnx, p.pny, p.pnz, p.brad));
        continue;
      }
      // Big triangles of this instance (area in model space at rest, approximated by uniform scale).
      final pos = p.pos, idx = p.idx;
      final s2 = sc * sc;
      var kept = 0;
      for (var k = 0; k < idx.length && kept < 64; k += 3) {
        final a = idx[k] * 3, b = idx[k + 1] * 3, c = idx[k + 2] * 3;
        final ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1], uz = pos[b + 2] - pos[a + 2];
        final vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1], vz = pos[c + 2] - pos[a + 2];
        final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
        final l = math.sqrt(nx * nx + ny * ny + nz * nz);
        final area = 0.5 * l * s2;
        if (area < minArea || l == 0) continue;
        kept++;
        cand.add((area, i, false, (pos[a] + pos[b] + pos[c]) / 3, (pos[a + 1] + pos[b + 1] + pos[c + 1]) / 3,
            (pos[a + 2] + pos[b + 2] + pos[c + 2]) / 3, nx / l, ny / l, nz / l, math.sqrt(area / s2)));
      }
    }
    cand.sort((x, y) => y.$1.compareTo(x.$1));
    final pick = <(double, int, bool, double, double, double, double, double, double, double)>[];
    for (final c in cand) {
      if (pick.length >= 15) break;
      var dup = false;
      for (final q in pick) {
        if (q.$2 != c.$2) continue;
        final dot = q.$7 * c.$7 + q.$8 * c.$8 + q.$9 * c.$9;
        if (dot.abs() < 0.995) continue;
        final off = (c.$4 - q.$4) * q.$7 + (c.$5 - q.$5) * q.$8 + (c.$6 - q.$6) * q.$9;
        if (off.abs() < 1e-3 * q.$10) {
          dup = true;
          break;
        }
      }
      if (!dup) pick.add(c);
    }
    _plInst = Int32List.fromList(<int>[for (final c in pick) c.$2]);
    _plSkipSelf = Uint8List.fromList(<int>[for (final c in pick) c.$3 ? 1 : 0]);
    _plLocal = Float64List.fromList(<double>[for (final c in pick) ...<double>[c.$4, c.$5, c.$6, c.$7, c.$8, c.$9]]);
    _plSize = Float64List.fromList(<double>[for (final c in pick) c.$10]);
  }

  // Atlas layout, kept so a swapped material (setNodeMaterial / setVariant) finds its coordinates.
  int _atlasTex = -1;
  Map<int, Rect> _slots = const <int, Rect>{};
  Float64List _u0 = Float64List(0), _v0 = Float64List(0);
  Int32List _ru = Int32List(0), _rv = Int32List(0);
  List<bool> _clampU = const <bool>[], _clampV = const <bool>[];

  /// Writes instance [i]'s texture coordinates for material [mi] (in its drawn image's pixels).
  static const int _sampleSize = 256;

  /// Fills each textured primitive's per-vertex [_Prim.key], [_Prim.metal] and [_Prim.rough]: every
  /// triangle averages its base-colour (and metal-rough) texture at its centroid and the three points
  /// halfway from the corners to it, on the level of a 256-pixel mip pyramid whose texels match the
  /// triangle's UV footprint, and a vertex takes the mean of the triangles at its position. The key is set
  /// at the material key's level (texKeyScale), so a plain or even texture lights as before; a texture of
  /// several surfaces (fur and belly, wood and chrome, brass and leather) is lit as those surfaces. Load
  /// time only (no per-frame cost but a few multiplies per vertex); the image still draws the detail.
  Future<void> _sampleLocal(
      List<_TexRef> texList, List<dynamic> imagesJ, Map<int, Uint8List> dataOf, _Reader r) async {
    final pix = <int, Uint8List?>{};
    final pyr = <int, List<Float32List>?>{};
    final lin = Float32List(256);
    for (var i = 0; i < 256; i++) {
      lin[i] = _srgbToLinear(i / 255);
    }
    Future<Uint8List?> pixels(int src) async {
      if (pix.containsKey(src)) return pix[src];
      Uint8List? out;
      var data = dataOf[src];
      if (data == null && src >= 0 && src < imagesJ.length) {
        final bv = (imagesJ[src] as Map)['bufferView'];
        if (bv is int && bv >= 0 && bv < r.views.length) data = r.view(bv);
      }
      if (data != null) {
        try {
          final codec = await ui.instantiateImageCodec(data, targetWidth: _sampleSize, targetHeight: _sampleSize);
          final frame = await codec.getNextFrame();
          codec.dispose();
          final bytes = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
          frame.image.dispose();
          if (bytes != null && bytes.lengthInBytes == _sampleSize * _sampleSize * 4) {
            out = bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes);
          }
        } catch (_) {}
      }
      return pix[src] = out;
    }

    // Levels 256, 128, ... 4 px of [src] (3 floats per texel: linear r, g, b for a base map, raw 0..1 for a
    // metal-rough map), each the box average of the one above: a triangle samples the level whose texel is
    // about its own size, so it averages its footprint rather than picking a grain of the texture.
    Future<List<Float32List>?> pyramid(int src, bool linear) async {
      final key = linear ? src : -1 - src;
      if (pyr.containsKey(key)) return pyr[key];
      final bytes = await pixels(src);
      if (bytes == null) return pyr[key] = null;
      var sz = _sampleSize;
      var cur = Float32List(sz * sz * 3);
      for (var i = 0; i < sz * sz; i++) {
        for (var c = 0; c < 3; c++) {
          final v = bytes[i * 4 + c];
          cur[i * 3 + c] = linear ? lin[v] : v / 255;
        }
      }
      final levels = <Float32List>[cur];
      while (sz > 4) {
        final h = sz >> 1;
        final nxt = Float32List(h * h * 3);
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < h; x++) {
            final a = ((2 * y) * sz + 2 * x) * 3, b = a + sz * 3;
            for (var c = 0; c < 3; c++) {
              nxt[(y * h + x) * 3 + c] = (cur[a + c] + cur[a + 3 + c] + cur[b + c] + cur[b + 3 + c]) / 4;
            }
          }
        }
        levels.add(nxt);
        cur = nxt;
        sz = h;
      }
      return pyr[key] = levels;
    }


    int wrap(double t, int mode, int n) {
      if (mode == 33071) {
        t = t.clamp(0.0, 1.0);
      } else if (mode == 33648) {
        final f = t - (t / 2).floorToDouble() * 2;
        t = f > 1 ? 2 - f : f;
      } else {
        t -= t.floorToDouble();
      }
      var k = (t * n).floor();
      if (k >= n) k = n - 1;
      if (k < 0) k = 0;
      return k;
    }

    for (final p in _prims) {
      final mt = _mats[p.material];
      final uv = p.uv;
      if (uv == null || mt.unlit) continue;
      final hasBase = mt.tex >= 0 && !mt.emissiveTextured && _texs[mt.tex].image != null;
      final base = hasBase ? await pyramid(texList[mt.tex].image, true) : null;
      final mr = mt.mrImage >= 0 && mt.metalF >= 0 ? await pyramid(mt.mrImage, false) : null;
      if (base == null && mr == null) continue;
      final ws = hasBase ? _texs[mt.tex].wrapS : 10497, wt = hasBase ? _texs[mt.tex].wrapT : 10497;
      final vc = p.vCount;
      final tu = Float64List(vc), tv = Float64List(vc);
      final c = math.cos(mt.ttRot), sn = math.sin(mt.ttRot);
      for (var k = 0; k < vc; k++) {
        var u = uv[k * 2], vv = uv[k * 2 + 1];
        if (mt.hasTT) {
          final su = u * mt.ttScaleU, sv = vv * mt.ttScaleV;
          u = c * su + sn * sv + mt.ttOffU;
          vv = -sn * su + c * sv + mt.ttOffV;
        }
        tu[k] = u;
        tv[k] = vv;
      }
      final acc = Float64List(vc * 5), cnt = Float64List(vc);
      final smp = Float64List(12);
      final idx = p.idx;
      for (var q = 0; q + 2 < idx.length; q += 3) {
        final a = idx[q], b = idx[q + 1], d = idx[q + 2];
        final cu = (tu[a] + tu[b] + tu[d]) / 3, cv = (tv[a] + tv[b] + tv[d]) / 3;
        // Mip level: texels about the size of the triangle's footprint (its UV area's square root).
        final area = ((tu[b] - tu[a]) * (tv[d] - tv[a]) - (tu[d] - tu[a]) * (tv[b] - tv[a])).abs() / 2;
        var lv = 0;
        var n = _sampleSize;
        final side = math.sqrt(area);
        while (n > 4 && side * n > 2) {
          n >>= 1;
          lv++;
        }
        final bl = base?[lv], ml = mr?[lv];
        var sr = 0.0, sg = 0.0, sb = 0.0, sm = 0.0, sro = 0.0;
        for (var s = 0; s < 4; s++) {
          final double u, v;
          if (s == 0) {
            u = cu;
            v = cv;
          } else {
            final e = s == 1 ? a : (s == 2 ? b : d);
            u = (tu[e] + cu) / 2;
            v = (tv[e] + cv) / 2;
          }
          final o = (wrap(v, wt, n) * n + wrap(u, ws, n)) * 3;
          if (bl != null) {
            final r = bl[o], g = bl[o + 1], b = bl[o + 2];
            sr += r;
            sg += g;
            sb += b;
            smp[s * 3] = r;
            smp[s * 3 + 1] = g;
            smp[s * 3 + 2] = b;
          }
          if (ml != null) {
            sro += ml[o + 1];
            sm += ml[o + 2];
          }
        }
        // A triangle whose footprint holds several colours (a big triangle over a painted map) has no one
        // colour to tone map at: it leans back to the texture's mean key, by how far its samples spread.
        // (Its vertices would otherwise carry different keys across a texture that varies in between.)
        final ks = mt.texKeyScale;
        var kr = sr / 4 * ks, kg = sg / 4 * ks, kb = sb / 4 * ks;
        if (base != null) {
          var spread = 0.0;
          for (var s = 0; s < 12; s++) {
            final dv = (smp[s] * ks - (s % 3 == 0 ? kr : (s % 3 == 1 ? kg : kb))).abs();
            if (dv > spread) spread = dv;
          }
          spread /= math.max(kr, math.max(kg, kb)) + 0.02;
          final wl = ((0.5 - spread) / 0.35).clamp(0.0, 1.0);
          kr = mt.texMeanR + (kr - mt.texMeanR) * wl;
          kg = mt.texMeanG + (kg - mt.texMeanG) * wl;
          kb = mt.texMeanB + (kb - mt.texMeanB) * wl;
        }
        for (final e in [a, b, d]) {
          final w = e * 5;
          acc[w] += kr;
          acc[w + 1] += kg;
          acc[w + 2] += kb;
          acc[w + 3] += sm / 4;
          acc[w + 4] += sro / 4;
          cnt[e]++;
        }
      }
      // Corners at one position share their value even when the mesh splits them (flat-shaded or UV seams),
      // or each facet would carry its own key and the surface would break into visible triangles.
      final group = <int, int>{};
      final rep = Int32List(vc);
      final pos = p.pos;
      for (var k = 0; k < vc; k++) {
        final h = Object.hash((pos[k * 3] * 1e4).round(), (pos[k * 3 + 1] * 1e4).round(), (pos[k * 3 + 2] * 1e4).round());
        final g = group.putIfAbsent(h, () => k);
        rep[k] = g;
        if (g != k) {
          for (var c = 0; c < 5; c++) {
            acc[g * 5 + c] += acc[k * 5 + c];
          }
          cnt[g] += cnt[k];
        }
      }
      for (var k = 0; k < vc; k++) {
        final g = rep[k];
        if (g == k) continue;
        for (var c = 0; c < 5; c++) {
          acc[k * 5 + c] = acc[g * 5 + c];
        }
        cnt[k] = cnt[g];
      }
      final key = base != null ? Float32List(vc * 3) : null;
      final met = mr != null ? Float32List(vc) : null;
      final rou = mr != null ? Float32List(vc) : null;
      for (var k = 0; k < vc; k++) {
        final w = k * 5;
        final cn = cnt[k];
        if (key != null) {
          for (var ch = 0; ch < 3; ch++) {
            key[k * 3 + ch] = cn > 0 ? (acc[w + ch] / cn).clamp(0.02, 1.0) : mt.texMean;
          }
        }
        if (met != null) {
          met[k] = cn > 0 ? (mt.metalF * acc[w + 3] / cn).clamp(0.0, 1.0) : mt.metallic;
          rou![k] = cn > 0 ? (mt.roughF * acc[w + 4] / cn).clamp(0.0, 1.0) : mt.roughness;
        }
      }
      p.key = key;
      p.metal = met;
      p.rough = rou;
    }
  }

  void _instUv(int i, int mi, Float32List out, int o) {
    final p = _prims[_instPrim[i]];
    final mt = _mats[mi];
    if (mt.drawTex < 0) return;
    final uv = p.uv;
    if (mt.tex < 0 || uv == null) {
      final u = mt.drawTex == _atlasTex ? _whiteU : 0.0, v = mt.drawTex == _atlasTex ? _whiteV : 0.0;
      for (var k = 0; k < p.vCount; k++) {
        out[o + k * 2] = u;
        out[o + k * 2 + 1] = v;
      }
      return;
    }
    final c = math.cos(mt.ttRot), sn = math.sin(mt.ttRot);
    final t = mt.tex;
    final slot = _slots[t];
    final tx = _texs[t];
    final w = tx.width.toDouble(), h = tx.height.toDouble();
    for (var k = 0; k < p.vCount; k++) {
      var u = uv[k * 2], vv = uv[k * 2 + 1];
      if (mt.hasTT) {
        final su = u * mt.ttScaleU, sv = vv * mt.ttScaleV;
        u = c * su + sn * sv + mt.ttOffU;
        vv = -sn * su + c * sv + mt.ttOffV;
      }
      if (slot != null) {
        u = (u - _u0[t]) / _ru[t];
        vv = (vv - _v0[t]) / _rv[t];
        if (_clampU[t] || u < 0 || u > 1) u = u.clamp(0.0, 1.0);
        if (_clampV[t] || vv < 0 || vv > 1) vv = vv.clamp(0.0, 1.0);
        out[o + k * 2] = slot.left + 0.5 + u * (slot.width - 1);
        out[o + k * 2 + 1] = slot.top + 0.5 + vv * (slot.height - 1);
      } else {
        out[o + k * 2] = u * w;
        out[o + k * 2 + 1] = vv * h;
      }
    }
  }

  static const double _gutter = 3;
  static const int _atlasMax = 4096;
  double _whiteU = 0, _whiteV = 0;

  /// Shelf-packs the textures [ids] (largest side first, halving the tile limit until they fit in
  /// _atlasMax²) plus a small white tile. Returns (width, height, tile rects in [ids] order, white).
  (int, int, List<Rect>, Rect)? _packAtlas(List<(double, double)> dims) {
    for (var limit = 2048; limit >= 32; limit ~/= 2) {
      final sizes = <(int, double, double)>[];
      for (var k = 0; k < dims.length; k++) {
        final (dw, dh) = dims[k];
        final sc = math.min(1.0, limit / math.max(dw, dh));
        sizes.add((k, math.max(4.0, (dw * sc).roundToDouble()), math.max(4.0, (dh * sc).roundToDouble())));
      }
      sizes.add((-1, 8, 8));
      sizes.sort((a, b) => b.$3.compareTo(a.$3));
      final rects = List<Rect>.filled(dims.length, Rect.zero);
      var white = Rect.zero;
      const pad = _gutter * 2 + 1;
      var x = 0.0, y = 0.0, rowH = 0.0, usedW = 0.0;
      var ok = true;
      for (final (k, w, h) in sizes) {
        if (x + w + pad > _atlasMax) {
          x = 0;
          y += rowH;
          rowH = 0;
        }
        if (w + pad > _atlasMax || y + h + pad > _atlasMax) {
          ok = false;
          break;
        }
        final r = Rect.fromLTWH(x + _gutter, y + _gutter, w, h);
        if (k < 0) {
          white = r;
        } else {
          rects[k] = r;
        }
        x += w + pad;
        if (x > usedW) usedW = x;
        if (h + pad > rowH) rowH = h + pad;
      }
      if (!ok) continue;
      return (usedW.ceil(), (y + rowH).ceil(), rects, white);
    }
    return null;
  }

  /// How a texture axis with coordinates [lo]..[hi] fits an atlas tile:
  /// (fits, first period, periods, clamp in lookup).
  static (bool, double, int, bool) _span(double lo, double hi, int wrap, double tol) {
    final inside = lo >= -tol && hi <= 1 + tol;
    if (wrap == 33071) return (true, 0, 1, true);
    if (inside) return (true, 0, 1, false);
    if (wrap == 33648) return (false, 0, 1, false);
    final a = (lo + tol).floorToDouble();
    final n = (hi - tol).ceil() - a.toInt();
    return (n >= 1 && n <= 64, a, n < 1 ? 1 : n, false);
  }

  /// Merges vertices whose every attribute (position, normal, uv, colour, morph deltas) is bit-identical
  /// and remaps [idx] in place: exporters often split vertices that differ in nothing, and each copy
  /// would be transformed and lit every frame. Lossless (a merged vertex lights the same). Null when
  /// nothing repeats.
  static (Float32List, Float32List, Float32List?, Float32List?, List<Float32List?>, List<Float32List?>)? _weld(
      Float32List pos,
      Float32List nrm,
      Float32List? uv,
      Float32List? col,
      List<Float32List?> tPos,
      List<Float32List?> tNrm,
      Uint32List idx) {
    final vc = pos.length ~/ 3;
    if (vc < 2) return null;
    final streams = <(Uint32List, int)>[
      (Uint32List.sublistView(pos), 3),
      (Uint32List.sublistView(nrm), 3),
      if (uv != null) (Uint32List.sublistView(uv), 2),
      if (col != null) (Uint32List.sublistView(col), 4),
      for (final t in tPos)
        if (t != null) (Uint32List.sublistView(t), 3),
      for (final t in tNrm)
        if (t != null) (Uint32List.sublistView(t), 3),
    ];
    var cap = 16;
    while (cap < vc * 2) {
      cap <<= 1;
    }
    final table = Int32List(cap)..fillRange(0, cap, -1);
    final remap = Int32List(vc);
    final keep = Int32List(vc); // new index -> first old index
    var nv = 0;
    bool same(int a, int b) {
      for (final (d, w) in streams) {
        final oa = a * w, ob = b * w;
        for (var c = 0; c < w; c++) {
          if (d[oa + c] != d[ob + c]) return false;
        }
      }
      return true;
    }

    for (var v = 0; v < vc; v++) {
      var h = 0x811C9DC5;
      for (final (d, w) in streams) {
        final o = v * w;
        for (var c = 0; c < w; c++) {
          h = ((h ^ d[o + c]) * 0x01000193) & 0xFFFFFFFF;
        }
      }
      var slot = h & (cap - 1);
      while (true) {
        final e = table[slot];
        if (e < 0) {
          table[slot] = nv;
          keep[nv] = v;
          remap[v] = nv++;
          break;
        }
        if (same(keep[e], v)) {
          remap[v] = e;
          break;
        }
        slot = (slot + 1) & (cap - 1);
      }
    }
    if (nv == vc) return null;
    for (var k = 0; k < idx.length; k++) {
      idx[k] = remap[idx[k]];
    }
    Float32List pick(Float32List a, int w) {
      final out = Float32List(nv * w);
      for (var n = 0; n < nv; n++) {
        final o = keep[n] * w;
        for (var c = 0; c < w; c++) {
          out[n * w + c] = a[o + c];
        }
      }
      return out;
    }

    return (
      pick(pos, 3),
      pick(nrm, 3),
      uv == null ? null : pick(uv, 2),
      col == null ? null : pick(col, 4),
      [for (final t in tPos) t == null ? null : pick(t, 3)],
      [for (final t in tNrm) t == null ? null : pick(t, 3)],
    );
  }

  static Float32List _smoothNormals(Float32List pos, Uint32List idx) {
    final nrm = Float32List(pos.length);
    for (var k = 0; k + 2 < idx.length; k += 3) {
      final a = idx[k] * 3, b = idx[k + 1] * 3, c = idx[k + 2] * 3;
      final ux = pos[b] - pos[a], uy = pos[b + 1] - pos[a + 1], uz = pos[b + 2] - pos[a + 2];
      final vx = pos[c] - pos[a], vy = pos[c + 1] - pos[a + 1], vz = pos[c + 2] - pos[a + 2];
      final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      nrm[a] += nx;
      nrm[a + 1] += ny;
      nrm[a + 2] += nz;
      nrm[b] += nx;
      nrm[b + 1] += ny;
      nrm[b + 2] += nz;
      nrm[c] += nx;
      nrm[c + 1] += ny;
      nrm[c + 2] += nz;
    }
    for (var o = 0; o < nrm.length; o += 3) {
      final l = math.sqrt(nrm[o] * nrm[o] + nrm[o + 1] * nrm[o + 1] + nrm[o + 2] * nrm[o + 2]);
      if (l > 0) {
        nrm[o] /= l;
        nrm[o + 1] /= l;
        nrm[o + 2] /= l;
      } else {
        nrm[o + 1] = 1;
      }
    }
    return nrm;
  }
}

double _d(Object? v) => v is num ? v.toDouble() : 0.0;

/// Column-major T * R * S into [m] at [o].
void _trs(Float64List m, int o, double tx, double ty, double tz, double qx, double qy, double qz, double qw, double sx,
    double sy, double sz) {
  final x2 = qx + qx, y2 = qy + qy, z2 = qz + qz;
  final xx = qx * x2, xy = qx * y2, xz = qx * z2;
  final yy = qy * y2, yz = qy * z2, zz = qz * z2;
  final wx = qw * x2, wy = qw * y2, wz = qw * z2;
  m[o] = (1 - (yy + zz)) * sx;
  m[o + 1] = (xy + wz) * sx;
  m[o + 2] = (xz - wy) * sx;
  m[o + 3] = 0;
  m[o + 4] = (xy - wz) * sy;
  m[o + 5] = (1 - (xx + zz)) * sy;
  m[o + 6] = (yz + wx) * sy;
  m[o + 7] = 0;
  m[o + 8] = (xz + wy) * sz;
  m[o + 9] = (yz - wx) * sz;
  m[o + 10] = (1 - (xx + yy)) * sz;
  m[o + 11] = 0;
  m[o + 12] = tx;
  m[o + 13] = ty;
  m[o + 14] = tz;
  m[o + 15] = 1;
}

/// out[oo] = a[ao] * b[bo] (column-major 4x4). [out] at [oo] must not alias [b] at [bo].
void _mul(Float64List out, int oo, Float64List a, int ao, Float64List b, int bo) {
  final a0 = a[ao], a1 = a[ao + 1], a2 = a[ao + 2], a3 = a[ao + 3];
  final a4 = a[ao + 4], a5 = a[ao + 5], a6 = a[ao + 6], a7 = a[ao + 7];
  final a8 = a[ao + 8], a9 = a[ao + 9], a10 = a[ao + 10], a11 = a[ao + 11];
  final a12 = a[ao + 12], a13 = a[ao + 13], a14 = a[ao + 14], a15 = a[ao + 15];
  for (var c = 0; c < 4; c++) {
    final bi = bo + c * 4;
    final b0 = b[bi], b1 = b[bi + 1], b2 = b[bi + 2], b3 = b[bi + 3];
    final oi = oo + c * 4;
    out[oi] = a0 * b0 + a4 * b1 + a8 * b2 + a12 * b3;
    out[oi + 1] = a1 * b0 + a5 * b1 + a9 * b2 + a13 * b3;
    out[oi + 2] = a2 * b0 + a6 * b1 + a10 * b2 + a14 * b3;
    out[oi + 3] = a3 * b0 + a7 * b1 + a11 * b2 + a15 * b3;
  }
}

class _Reader {
  _Reader(Map<String, dynamic> j, this.bin)
      : accessors = (j['accessors'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[],
        views = (j['bufferViews'] as List?)?.cast<Map<String, dynamic>>() ?? const <Map<String, dynamic>>[];

  final ByteData bin;
  final List<Map<String, dynamic>> accessors;
  final List<Map<String, dynamic>> views;

  static int _comps(String? t) => switch (t) {
        'SCALAR' => 1,
        'VEC2' => 2,
        'VEC3' => 3,
        'VEC4' => 4,
        'MAT2' => 4,
        'MAT3' => 9,
        'MAT4' => 16,
        _ => 1,
      };

  static int _size(int ct) => switch (ct) {
        5120 || 5121 => 1,
        5122 || 5123 => 2,
        _ => 4,
      };

  Uint8List view(int bv) {
    final v = views[bv];
    final o = (v['byteOffset'] as int?) ?? 0;
    final l = (v['byteLength'] as int?) ?? 0;
    final end = math.min(o + l, bin.lengthInBytes);
    return Uint8List.sublistView(bin, math.min(o, end), end);
  }

  double _read(int at, int ct, bool norm) {
    if (at < 0 || at + _size(ct) > bin.lengthInBytes) return 0;
    switch (ct) {
      case 5126:
        return bin.getFloat32(at, Endian.little);
      case 5121:
        final v = bin.getUint8(at);
        return norm ? v / 255.0 : v.toDouble();
      case 5123:
        final v = bin.getUint16(at, Endian.little);
        return norm ? v / 65535.0 : v.toDouble();
      case 5120:
        final v = bin.getInt8(at);
        return norm ? math.max(v / 127.0, -1.0) : v.toDouble();
      case 5122:
        final v = bin.getInt16(at, Endian.little);
        return norm ? math.max(v / 32767.0, -1.0) : v.toDouble();
      case 5125:
        final v = bin.getUint32(at, Endian.little);
        return norm ? v / 4294967295.0 : v.toDouble();
    }
    return 0;
  }

  int _readInt(int at, int ct) {
    if (at < 0 || at + _size(ct) > bin.lengthInBytes) return 0;
    switch (ct) {
      case 5121:
        return bin.getUint8(at);
      case 5123:
        return bin.getUint16(at, Endian.little);
      case 5125:
        return bin.getUint32(at, Endian.little);
      case 5120:
        return bin.getInt8(at);
      case 5122:
        return bin.getInt16(at, Endian.little);
      case 5126:
        return bin.getFloat32(at, Endian.little).toInt();
    }
    return 0;
  }

  /// All components of an accessor as floats (normalised integers mapped to 0..1 / -1..1).
  Float32List floats(int ai) {
    if (ai < 0 || ai >= accessors.length) return Float32List(0);
    final a = accessors[ai];
    final count = (a['count'] as int?) ?? 0;
    final nc = _comps(a['type'] as String?);
    final ct = (a['componentType'] as int?) ?? 5126;
    final norm = a['normalized'] == true;
    final out = Float32List(count * nc);
    final bv = a['bufferView'];
    final cs = _size(ct);
    if (bv is int && bv >= 0 && bv < views.length) {
      final v = views[bv];
      final base = ((v['byteOffset'] as int?) ?? 0) + ((a['byteOffset'] as int?) ?? 0);
      final stride = (v['byteStride'] as int?) ?? (cs * nc);
      if (ct == 5126 && stride == 4 * nc && base >= 0 && base + count * stride <= bin.lengthInBytes) {
        final b = bin;
        for (var i = 0; i < count * nc; i++) {
          out[i] = b.getFloat32(base + i * 4, Endian.little);
        }
      } else {
        for (var i = 0; i < count; i++) {
          final at = base + i * stride;
          for (var c = 0; c < nc; c++) {
            out[i * nc + c] = _read(at + c * cs, ct, norm);
          }
        }
      }
    }
    final sp = a['sparse'] as Map<String, dynamic>?;
    if (sp != null) {
      final sc = (sp['count'] as int?) ?? 0;
      final ij = sp['indices'] as Map<String, dynamic>?;
      final vj = sp['values'] as Map<String, dynamic>?;
      final ib = ij?['bufferView'], vb = vj?['bufferView'];
      if (ib is int && vb is int && ib < views.length && vb < views.length) {
        final ict = (ij!['componentType'] as int?) ?? 5125;
        final iBase = ((views[ib]['byteOffset'] as int?) ?? 0) + ((ij['byteOffset'] as int?) ?? 0);
        final vBase = ((views[vb]['byteOffset'] as int?) ?? 0) + ((vj!['byteOffset'] as int?) ?? 0);
        for (var s = 0; s < sc; s++) {
          final target = _readInt(iBase + s * _size(ict), ict);
          if (target < 0 || target >= count) continue;
          for (var c = 0; c < nc; c++) {
            out[target * nc + c] = _read(vBase + (s * nc + c) * cs, ct, norm);
          }
        }
      }
    }
    return out;
  }

  Uint32List indices(int ai) {
    if (ai < 0 || ai >= accessors.length) return Uint32List(0);
    final a = accessors[ai];
    final count = (a['count'] as int?) ?? 0;
    final ct = (a['componentType'] as int?) ?? 5125;
    final out = Uint32List(count);
    final bv = a['bufferView'];
    if (bv is! int || bv < 0 || bv >= views.length) return out;
    final v = views[bv];
    final base = ((v['byteOffset'] as int?) ?? 0) + ((a['byteOffset'] as int?) ?? 0);
    final cs = _size(ct);
    final stride = (v['byteStride'] as int?) ?? cs;
    final b = bin;
    if (base < 0 || base + count * stride > b.lengthInBytes) {
      for (var i = 0; i < count; i++) {
        out[i] = _readInt(base + i * stride, ct);
      }
    } else if (ct == 5123) {
      for (var i = 0; i < count; i++) {
        out[i] = b.getUint16(base + i * stride, Endian.little);
      }
    } else if (ct == 5125) {
      for (var i = 0; i < count; i++) {
        out[i] = b.getUint32(base + i * stride, Endian.little);
      }
    } else {
      for (var i = 0; i < count; i++) {
        out[i] = _readInt(base + i * stride, ct);
      }
    }
    return out;
  }

  /// COLOR_0 as RGBA floats (VEC3 gets alpha 1).
  Float32List colors(int ai) {
    final f = floats(ai);
    final nc = _comps(accessors[ai]['type'] as String?);
    if (nc == 4) return f;
    final n = f.length ~/ 3;
    final out = Float32List(n * 4);
    for (var i = 0; i < n; i++) {
      out[i * 4] = f[i * 3];
      out[i * 4 + 1] = f[i * 3 + 1];
      out[i * 4 + 2] = f[i * 3 + 2];
      out[i * 4 + 3] = 1;
    }
    return out;
  }
}

class _TexRef {
  _TexRef(this.image, this.wrapS, this.wrapT);
  final int image, wrapS, wrapT;
}

class _Tex {
  _Tex(this.image, this.wrapS, this.wrapT)
      : width = image?.width ?? 1,
        height = image?.height ?? 1 {
    final img = image;
    if (img != null) {
      paint = Paint()
        ..shader = ImageShader(img, _tile(wrapS), _tile(wrapT), Matrix4.identity().storage,
            filterQuality: FilterQuality.medium);
    }
  }
  static TileMode _tile(int w) => switch (w) {
        33071 => TileMode.clamp,
        33648 => TileMode.mirror,
        _ => TileMode.repeated,
      };
  final ui.Image? image;
  final int wrapS, wrapT;
  final int width, height;
  Paint? paint;
}

class _Mat {
  double r = 1, g = 1, b = 1, a = 1;
  double metallic = 1, roughness = 1;
  // The factors before a metal-rough map's mean scaled them (-1: no map), for the per-vertex values.
  double metalF = -1, roughF = -1;
  double er = 0, eg = 0, eb = 0;
  bool unlit = false, blend = false, mask = false, doubleSided = false, emissiveTextured = false;
  double cutoff = 0.5;
  double clearcoat = 0, clearcoatRoughness = 0, specBoost = 1;
  int tex = -1, texCoord = 0;
  int drawTex = -1;
  int mrImage = -1;
  double texMean = 0.2; // mean linear luminance of the base colour texture
  // texMean per channel: the level of texMean with the hue of the texture's mean colour (see _Scratch.texM).
  double texMeanR = 0.2, texMeanG = 0.2, texMeanB = 0.2;
  // texMean over the plain mean luminance: the per-vertex keys are set at the same level (see _Prim.key).
  double texKeyScale = 1;
  int emTex = -1; // emissive map drawn as an additive pass when there is also a base texture // metallicRoughness map: its mean scales the factors (no per-pixel maps) // image the triangles are drawn with (own texture, the atlas, or -1)
  bool hasTT = false;
  double ttOffU = 0, ttOffV = 0, ttScaleU = 1, ttScaleV = 1, ttRot = 0;
}

class _MeshDef {
  final List<_Prim> prims = <_Prim>[];
  int targetCount = 0;
  List<String> targetNames = const <String>[];
  Float32List weights = Float32List(0);
}

class _Prim {
  _Prim(this.pos, this.nrm, this.uv, this.col, this.idx, this.material)
      : vCount = pos.length ~/ 3,
        colAlpha = _anyAlpha(col);
  final Float32List pos, nrm;
  final Float32List? uv, col;
  final Uint32List idx;
  final int material, vCount;
  final bool colAlpha;
  // Per vertex, sampled at load from the textures around it (null: none): the local linear base colour
  // (3 per vertex, the tone-map key, see _Scratch.texM), metalness and roughness (factor x the local
  // metal-rough map). A texture that holds several surfaces (wood and chrome, fur and belly, brass and
  // leather) is then lit as those surfaces, not as one average.
  Float32List? key, metal, rough;
  int index = 0;
  // Bounding sphere (local) and, for a flat part (thickness < 2% of its size), its mid plane.
  double bcx = 0, bcy = 0, bcz = 0, brad = 0;
  bool planar = false;
  double pnx = 0, pny = 0, pnz = 1;

  // The positions as the file has them (before _weld), for analyze: its plane fit weights every vertex.
  Float32List? analyzePos;

  void analyze() {
    final pos = analyzePos ?? this.pos;
    analyzePos = null;
    final vCount = pos.length ~/ 3;
    var x0 = double.infinity, y0 = double.infinity, z0 = double.infinity;
    var x1 = -double.infinity, y1 = -double.infinity, z1 = -double.infinity;
    for (var i = 0; i < pos.length; i += 3) {
      final x = pos[i], y = pos[i + 1], z = pos[i + 2];
      if (x < x0) x0 = x;
      if (y < y0) y0 = y;
      if (z < z0) z0 = z;
      if (x > x1) x1 = x;
      if (y > y1) y1 = y;
      if (z > z1) z1 = z;
    }
    bcx = (x0 + x1) / 2;
    bcy = (y0 + y1) / 2;
    bcz = (z0 + z1) / 2;
    var r2 = 0.0, cxx = 0.0, cxy = 0.0, cxz = 0.0, cyy = 0.0, cyz = 0.0, czz = 0.0;
    for (var i = 0; i < pos.length; i += 3) {
      final dx = pos[i] - bcx, dy = pos[i + 1] - bcy, dz = pos[i + 2] - bcz;
      final d2 = dx * dx + dy * dy + dz * dz;
      if (d2 > r2) r2 = d2;
      cxx += dx * dx;
      cxy += dx * dy;
      cxz += dx * dz;
      cyy += dy * dy;
      cyz += dy * dz;
      czz += dz * dz;
    }
    brad = math.sqrt(r2);
    if (vCount < 3 || brad == 0) return;
    // Smallest-variance axis: power iteration on (trace * I - C).
    final tr = cxx + cyy + czz;
    var nx = 0.577, ny = 0.577, nz = 0.577;
    for (var it = 0; it < 60; it++) {
      final ax = (tr - cxx) * nx - cxy * ny - cxz * nz;
      final ay = -cxy * nx + (tr - cyy) * ny - cyz * nz;
      final az = -cxz * nx - cyz * ny + (tr - czz) * nz;
      final l = math.sqrt(ax * ax + ay * ay + az * az);
      if (l == 0) return;
      nx = ax / l;
      ny = ay / l;
      nz = az / l;
    }
    var lo = double.infinity, hi = -double.infinity;
    for (var i = 0; i < pos.length; i += 3) {
      final d = (pos[i] - bcx) * nx + (pos[i + 1] - bcy) * ny + (pos[i + 2] - bcz) * nz;
      if (d < lo) lo = d;
      if (d > hi) hi = d;
    }
    if (hi - lo <= 0.02 * 2 * brad) {
      planar = true;
      pnx = nx;
      pny = ny;
      pnz = nz;
      final mid = (lo + hi) / 2;
      bcx += nx * mid;
      bcy += ny * mid;
      bcz += nz * mid;
    }
  }
  final List<Float32List?> tPos = <Float32List?>[];
  final Map<int, int> variants = <int, int>{}; // KHR_materials_variants: variant -> material
  final List<Float32List?> tNrm = <Float32List?>[];

  static bool _anyAlpha(Float32List? c) {
    if (c == null) return false;
    for (var i = 3; i < c.length; i += 4) {
      if (c[i] < 0.999) return true;
    }
    return false;
  }
}

/// Per-frame inputs for one mesh. Create once per widget; mutate every frame; no allocation needed.
class MeshScene {
  MeshScene(this.mesh)
      : _local = Float64List.fromList(mesh._rest),
        _hidden = Uint8List(mesh._nodeNames.length),
        _weights = <Float32List?>[for (final w in mesh._nodeWeights) w == null ? null : Float32List.fromList(w)],
        _matColor = Float32List(4 * mesh._mats.length)..fillRange(0, 4 * mesh._mats.length, 1),
        _matEmissive = Float32List(3 * mesh._mats.length),
        _matEmissiveSet = Uint8List(mesh._mats.length),
        _matBase = Float32List(4 * mesh._mats.length)..fillRange(0, 4 * mesh._mats.length, double.nan),
        _matRough = Float32List(mesh._mats.length)..fillRange(0, mesh._mats.length, double.nan),
        _matMetal = Float32List(mesh._mats.length)..fillRange(0, mesh._mats.length, double.nan),
        _matDepthBias = Float32List(mesh._mats.length),
        _instMat = Int32List(mesh._instNode.length)..fillRange(0, mesh._instNode.length, -1);

  /// BLEND triangles are drawn after every opaque one (true, the default: glass, fades) or sorted with
  /// them by depth (false: floor decals and contact shadows that pieces stand on). Addition.
  bool blendLast = true;

  final Mesh3D mesh;

  /// Model space -> world space.
  Matrix4 root = Matrix4.identity();

  final Float64List _local;
  final Uint8List _hidden;
  final List<Float32List?> _weights;
  final Float32List _matColor;
  final Float32List _matEmissive;
  final Uint8List _matEmissiveSet;
  final Float32List _matBase, _matRough, _matMetal, _matDepthBias;
  final Int32List _instMat; // material override per instance, -1 = the file's

  /// Draws every primitive of [nodeName] with [materialName] instead of its own (null resets) (addition).
  /// The material's texture comes with it (e.g. a colourway that is a different base colour texture).
  void setNodeMaterial(String nodeName, String? materialName) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return;
    final mi = materialName == null ? -1 : (mesh._matIndex[materialName] ?? -2);
    if (mi == -2) return;
    for (var i = 0; i < mesh._instNode.length; i++) {
      if (ids.contains(mesh._instNode[i]) && _instMat[i] != mi) {
        _instMat[i] = mi;
      }
    }
  }

  /// Applies a KHR_materials_variants variant to the primitives of [nodeName] (every node when null);
  /// [variant] null goes back to the file's materials (addition). See [Mesh3D.variantNames].
  void setVariant(String? variant, {String? nodeName}) {
    final vi = variant == null ? -1 : mesh._variantNames.indexOf(variant);
    if (variant != null && vi < 0) return;
    final ids = nodeName == null ? null : mesh._nodeIndex[nodeName];
    if (nodeName != null && ids == null) return;
    for (var i = 0; i < mesh._instNode.length; i++) {
      if (ids != null && !ids.contains(mesh._instNode[i])) continue;
      final m = vi < 0 ? -1 : (mesh._prims[mesh._instPrim[i]].variants[vi] ?? -1);
      if (_instMat[i] != m) {
        _instMat[i] = m;
      }
    }
  }

  /// Replaces the material's base colour factor with linear [r], [g], [b], [a] (any size: > 1 is a gain);
  /// its texture stays (addition). Use [clearMaterialBaseColor] to go back to the file's factor.
  /// [setMaterialColor] still multiplies on top.
  void setMaterialBaseColor(String materialName, double r, double g, double b, [double a = 1]) {
    final i = mesh._matIndex[materialName];
    if (i == null) return;
    _matBase[i * 4] = r;
    _matBase[i * 4 + 1] = g;
    _matBase[i * 4 + 2] = b;
    _matBase[i * 4 + 3] = a;
  }

  void clearMaterialBaseColor(String materialName) {
    final i = mesh._matIndex[materialName];
    if (i != null) _matBase.fillRange(i * 4, i * 4 + 4, double.nan);
  }

  /// Multiplies the base colour by linear factors (any size, > 1 brightens); like [setMaterialColor]
  /// without the sRGB decode (addition). Resets with setMaterialColor(name, null).
  void setMaterialColorLinear(String materialName, double r, double g, double b, [double a = 1]) {
    final i = mesh._matIndex[materialName];
    if (i == null) return;
    _matColor[i * 4] = r;
    _matColor[i * 4 + 1] = g;
    _matColor[i * 4 + 2] = b;
    _matColor[i * 4 + 3] = a;
  }

  /// Adds linear emission (any size: 3 = three times white) (addition). Resets with
  /// setMaterialEmissive(name, null).
  void setMaterialEmissiveLinear(String materialName, double r, double g, double b) {
    final i = mesh._matIndex[materialName];
    if (i == null) return;
    _matEmissiveSet[i] = 1;
    _matEmissive[i * 3] = r;
    _matEmissive[i * 3 + 1] = g;
    _matEmissive[i * 3 + 2] = b;
  }

  /// Overrides roughness (0..1) of a material; null resets (addition).
  void setMaterialRoughness(String materialName, double? roughness) {
    final i = mesh._matIndex[materialName];
    if (i != null) _matRough[i] = roughness ?? double.nan;
  }

  /// Moves a material's triangles [bias] view-space units towards the camera in the depth sort (0
  /// resets) (addition). For a part laid into another, such as an inner ear in its shell or a patch on
  /// a body: with no z-buffer, two nearly coincident surfaces otherwise interleave where they cross.
  /// Keep it below the gap to anything that should still cover the part.
  void setMaterialDepthBias(String materialName, double bias) {
    final i = mesh._matIndex[materialName];
    if (i != null) _matDepthBias[i] = bias;
  }

  /// Overrides metalness (0..1) of a material; null resets (addition).
  void setMaterialMetallic(String materialName, double? metallic) {
    final i = mesh._matIndex[materialName];
    if (i != null) _matMetal[i] = metallic ?? double.nan;
  }

  void setNodeTransform(String nodeName, Matrix4 local) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return;
    final s = local.storage;
    for (final i in ids) {
      _local.setRange(i * 16, i * 16 + 16, s);
    }
  }

  /// Undo [setNodeTransform]: back to the file's own local transform.
  void resetNodeTransform(String nodeName) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return;
    for (final i in ids) {
      _local.setRange(i * 16, i * 16 + 16, mesh._rest, i * 16);
    }
  }

  /// The file's own local transform of a node (to compose with, e.g. rest * rotation).
  Matrix4 restTransform(String nodeName) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return Matrix4.identity();
    return Matrix4.fromFloat64List(mesh._rest.sublist(ids.first * 16, ids.first * 16 + 16));
  }

  /// Hides or shows a node and everything under it.
  void setNodeVisible(String nodeName, bool visible) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return;
    for (final i in ids) {
      _hidden[i] = visible ? 0 : 1;
    }
  }

  void setMorphWeights(String nodeName, List<double> weights) {
    final ids = mesh._nodeIndex[nodeName];
    if (ids == null) return;
    for (final i in ids) {
      final w = _weights[i];
      if (w == null) continue;
      for (var t = 0; t < w.length; t++) {
        w[t] = t < weights.length ? weights[t] : 0;
      }
    }
  }

  /// Multiplies the material's base colour (alpha multiplies opacity). Null resets.
  void setMaterialColor(String materialName, Color? color) {
    final i = mesh._matIndex[materialName];
    if (i == null) return;
    if (color == null) {
      _matColor.fillRange(i * 4, i * 4 + 4, 1);
      return;
    }
    _matColor[i * 4] = _srgbToLinear(color.r);
    _matColor[i * 4 + 1] = _srgbToLinear(color.g);
    _matColor[i * 4 + 2] = _srgbToLinear(color.b);
    _matColor[i * 4 + 3] = color.a;
  }

  /// Adds emission to a material. Null resets to the file's emissive.
  void setMaterialEmissive(String materialName, Color? color) {
    final i = mesh._matIndex[materialName];
    if (i == null) return;
    if (color == null) {
      _matEmissiveSet[i] = 0;
      return;
    }
    _matEmissiveSet[i] = 1;
    _matEmissive[i * 3] = _srgbToLinear(color.r) * color.a;
    _matEmissive[i * 3 + 1] = _srgbToLinear(color.g) * color.a;
    _matEmissive[i * 3 + 2] = _srgbToLinear(color.b) * color.a;
  }

  /// Where a node's origin lands on screen (in [viewport]'s coordinate space) after the current pose
  /// (for overlays, labels). Behind the camera it is far off screen.
  Offset projectNode(String nodeName, MeshCamera camera, Rect viewport) {
    final p = nodeWorldPosition(nodeName);
    final s = mesh._scratch ??= _Scratch(mesh);
    s.computeView(camera);
    final v = s.view;
    final x = p[0], y = p[1], z = p[2];
    final vx = v[0] * x + v[4] * y + v[8] * z + v[12];
    final vy = v[1] * x + v[5] * y + v[9] * z + v[13];
    final vz = v[2] * x + v[6] * y + v[10] * z + v[14];
    final k = 0.5 * viewport.height / math.tan(camera.fovYDegrees * math.pi / 360);
    final d = vz < -1e-6 ? -vz : 1e-6;
    return Offset(viewport.center.dx + vx * k / d, viewport.center.dy - vy * k / d);
  }

  /// World-space position of a node's origin after the current pose: [x, y, z] (addition).
  Float64List nodeWorldPosition(String nodeName) {
    final ids = mesh._nodeIndex[nodeName];
    final out = Float64List(3);
    if (ids == null) return out;
    final s = mesh._scratch ??= _Scratch(mesh);
    s.computeGlobals(this);
    final o = ids.first * 16;
    out[0] = s.globals[o + 12];
    out[1] = s.globals[o + 13];
    out[2] = s.globals[o + 14];
    return out;
  }
}

double _srgbToLinear(double c) => c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

class MeshCamera {
  MeshCamera({
    this.eyeX = 0,
    this.eyeY = 0,
    this.eyeZ = 3,
    this.targetX = 0,
    this.targetY = 0,
    this.targetZ = 0,
    this.fovYDegrees = 35,
    this.near = 0.05,
    this.far = 100,
  });

  double eyeX, eyeY, eyeZ;
  double targetX, targetY, targetZ;

  /// Vertical field of view. SceneKit's default camera is 60°; Filament ports state their own.
  double fovYDegrees;
  double near, far;

  /// The camera's up vector (addition; default +Y). Set it for a rolled camera.
  double upX = 0, upY = 1, upZ = 0;
}

class MeshLighting {
  MeshLighting({
    this.keyDirX = -0.4,
    this.keyDirY = -0.8,
    this.keyDirZ = -0.5,
    this.keyColor = const Color(0xFFFFFFFF),
    this.keyIntensity = 1.0,
    this.fillDirX = 0.6,
    this.fillDirY = -0.2,
    this.fillDirZ = -0.4,
    this.fillColor = const Color(0xFFFFFFFF),
    this.fillIntensity = 0.35,
    this.skyColor = const Color(0xFFDDE4F0),
    this.groundColor = const Color(0xFF3A3530),
    this.ambientIntensity = 0.55,
    this.rimColor = const Color(0xFFFFFFFF),
    this.rimIntensity = 0.25,
    this.specularIntensity = 0.6,
    this.exposure = 1.0,
  });

  /// Directions the light travels (world space, need not be normalised).
  double keyDirX, keyDirY, keyDirZ;
  Color keyColor;
  double keyIntensity;
  double fillDirX, fillDirY, fillDirZ;
  Color fillColor;
  double fillIntensity;

  /// Hemisphere ambient standing in for the IBL: sky from +Y, ground from -Y.
  Color skyColor, groundColor;
  double ambientIntensity;
  Color rimColor;
  double rimIntensity;
  double specularIntensity;
  double exposure;

  /// Strength of the sky/ground reflection on metals and at grazing angles (addition; 0 turns it off).
  double reflectionIntensity = 1.0;

  /// Studio environment reflected by metals and glossy surfaces (additions): a floor below, a sky above
  /// and a bright band at the horizon. Null colours derive from [groundColor] (floor, x0.3) and
  /// [skyColor] (sky x0.5; horizon halfway to white). Softboxes are vertical light strips fixed to the
  /// camera at view-space reflection x = [softboxCenters] (-1 left .. 1 right), [softboxWidth] wide;
  /// set [softboxIntensity] to 0 to remove them.
  Color? envFloorColor, envHorizonColor, envSkyColor;
  Color softboxColor = const Color(0xFFFFFFFF);
  double softboxIntensity = 1.6;
  List<double> softboxCenters = const <double>[-0.62, 0.5];
  double softboxWidth = 0.14;

  /// Filmic (ACES-like) tone map on, or a plain clamp when false (addition).
  bool toneMap = true;

  /// With [toneMap]: Filament's ACES legacy (Stephen Hill's fitted RRT + ODT with its colour matrices, the
  /// 1 / 0.6 boost included) instead of the default per-channel curve (addition). The matrices desaturate
  /// bright colours as Filament and SceneKit's ACES do (a lit orange goes pale peach, not yellow); the
  /// default curve keeps hues and pushes a bright orange towards yellow as its red saturates. Use it when
  /// matching a Filament / SceneKit twin that uses ACES; [exposure] keeps its meaning.
  bool filamentAces = false;

  /// With a [textureGain] above 1: apply the gain with one saveLayer carrying a ColorFilter.matrix, the
  /// path before 2026-11-29, instead of drawing the mesh into an image and adding it once more (addition,
  /// per scene). Kept for a block that renders correctly that way on the device and not with the image.
  bool gainByLayer = false;

  /// How far lighting may brighten a textured surface past its texture (addition; 1 = never, which is
  /// all a multiply can do). 1.3-1.6 lets a lit texture read like Filament's. Above 1 the mesh is drawn
  /// into an image that is drawn once and added once more at opacity gain - 1 (twice above 2).
  double textureGain = 1.6;
}

abstract final class MeshPainter {
  /// Draws [scene] into [viewport] (the camera's aspect is the viewport's), clipped to it. Draws
  /// nothing until the mesh's textures are decoded. Allocates nothing per frame after the first but
  /// the Vertices handed to the canvas.
  static void paint(Canvas canvas, Rect viewport, MeshScene scene, MeshCamera camera, MeshLighting lighting) {
    final mesh = scene.mesh;
    if (!mesh._ready || viewport.isEmpty) return;
    final s = mesh._scratch ??= _Scratch(mesh);
    s.paint(canvas, viewport, scene, camera, lighting);
  }

  /// Decoded textures are ready (the first paint after this draws everything).
  static bool ready(Mesh3D mesh) => mesh._ready;

  /// Triangles drawn by the last paint of [mesh] (after culling and clipping), for tests (addition).
  static int lastTriangleCount(Mesh3D mesh) => mesh._scratch?.lastDrawn ?? 0;

  /// drawVertices calls made by the last paint of [mesh], for tests (addition).
  static int lastDrawCalls(Mesh3D mesh) => mesh._scratch?.lastCalls ?? 0;
}

// ------------------------------------------------------------------ renderer

const int _lutSize = 4096; // indexed by sqrt(x) * 1024, x in [0, 16)

class _Scratch {
  _Scratch(this.m)
      : globals = Float64List(16 * m._nodeNames.length),
        visible = Uint8List(m._nodeNames.length),
        vx = Float32List(m._vertexCount + 64),
        vy = Float32List(m._vertexCount + 64),
        vz = Float32List(m._vertexCount + 64),
        sx = Float32List(m._vertexCount + 64),
        sy = Float32List(m._vertexCount + 64),
        col = Int32List(m._vertexCount + 64),
        stamp = Int32List(m._vertexCount + 64),
        uv = Float32List(2 * (m._vertexCount + 64)),
        candV = Int32List(3 * (m._triangleCount + 64)),
        candTex = Int32List(m._triangleCount + 64),
        candDepth = Float32List(m._triangleCount + 64),
        keys = Uint32List(m._triangleCount + 64),
        keys2 = Uint32List(m._triangleCount + 64),
        ord = Int32List(m._triangleCount + 64),
        ord2 = Int32List(m._triangleCount + 64),
        outPos = Float32List(6 * (m._triangleCount + 64)),
        outUv = Float32List(6 * (m._triangleCount + 64)),
        outCol = Int32List(3 * (m._triangleCount + 64)),
        morphPos = List<Float32List?>.filled(m._instNode.length, null),
        morphNrm = List<Float32List?>.filled(m._instNode.length, null),
        uvMat = Int32List.fromList(<int>[for (final p in m._instPrim) m._prims[p].material]) {
    uv.setRange(0, m._uvPix.length, m._uvPix);
    vCap = vx.length;
    cCap = candTex.length;
  }

  final Mesh3D m;
  final Float64List globals;
  final Uint8List visible;
  final Float64List view = Float64List(16);
  final Float64List _rootTmp = Float64List(16);
  final Float64List _mv = Float64List(16);
  Float32List vx, vy, vz, sx, sy, uv;
  Int32List col, stamp;
  Int32List candV, candTex, ord, ord2;
  Float32List candDepth;
  Uint32List keys, keys2;
  Float32List outPos, outUv;
  Int32List outCol;
  final List<Float32List?> morphPos, morphNrm;
  final Int32List uvMat; // material whose coordinates are in uv[] per instance
  late final Int32List instFrame = Int32List(m._instNode.length);
  late final Float32List instSign = Float32List(m._instNode.length);
  late final Int32List instMat = Int32List(m._instNode.length);
  final Map<int, Paint> _emPaints = <int, Paint>{};

  /// Emissive maps on materials that also have a base texture: one additive (plus) pass after the
  /// sorted draw, front faces only. Additive light needs no order; it is not hidden by other parts
  /// in front of it (fine for a globe's city lights, a screen's glow).
  void _emissivePass(Canvas canvas, MeshScene scene, double near) {
    final emUv = m._emUv!;
    for (var ii = 0; ii < m._instNode.length; ii++) {
      if (instFrame[ii] != frame) continue;
      final mi = instMat[ii];
      final mt = m._mats[mi];
      if (mt.emTex < 0) continue;
      var er = mt.er, eg = mt.eg, eb = mt.eb;
      if (scene._matEmissiveSet[mi] == 1) {
        er += scene._matEmissive[mi * 3];
        eg += scene._matEmissive[mi * 3 + 1];
        eb += scene._matEmissive[mi * 3 + 2];
      }
      if (er + eg + eb <= 0) continue;
      final c = (255 << 24) | _rgb(er, eg, eb, 1, 1, 1);
      final prim = m._prims[m._instPrim[ii]];
      final vOff = m._instVOff[ii];
      final idx = prim.idx;
      final sg = instSign[ii];
      final cull = !mt.doubleSided;
      var n = 0;
      for (var q = 0; q < idx.length; q += 3) {
        final ga = vOff + idx[q], gb = vOff + idx[q + 1], gc = vOff + idx[q + 2];
        if (!(vz[ga] < -near && vz[gb] < -near && vz[gc] < -near)) continue;
        final xa = sx[ga], xb = sx[gb], xc = sx[gc], ya = sy[ga], yb = sy[gb], yc = sy[gc];
        final area = (xb - xa) * (yc - ya) - (xc - xa) * (yb - ya);
        if (area == 0 || (cull && area * sg > 0)) continue;
        final w = n * 6;
        outPos[w] = xa;
        outPos[w + 1] = ya;
        outPos[w + 2] = xb;
        outPos[w + 3] = yb;
        outPos[w + 4] = xc;
        outPos[w + 5] = yc;
        outUv[w] = emUv[ga * 2];
        outUv[w + 1] = emUv[ga * 2 + 1];
        outUv[w + 2] = emUv[gb * 2];
        outUv[w + 3] = emUv[gb * 2 + 1];
        outUv[w + 4] = emUv[gc * 2];
        outUv[w + 5] = emUv[gc * 2 + 1];
        outCol[n * 3] = c;
        outCol[n * 3 + 1] = c;
        outCol[n * 3 + 2] = c;
        n++;
      }
      if (n == 0) continue;
      final paint = _emPaints.putIfAbsent(mt.emTex, () {
        return Paint()
          ..shader = m._texs[mt.emTex].paint!.shader
          ..blendMode = BlendMode.plus;
      });
      final vtx = ui.Vertices.raw(VertexMode.triangles, Float32List.sublistView(outPos, 0, n * 6),
          colors: Int32List.sublistView(outCol, 0, n * 3), textureCoordinates: Float32List.sublistView(outUv, 0, n * 6));
      canvas.drawVertices(vtx, BlendMode.modulate, paint);
      vtx.dispose();
      lastCalls++;
    }
  }
  late int vCap, cCap;
  final Int32List _hist = Int32List(2048);
  final Float32List tmLut = Float32List(_lutSize);
  final Uint8List encLut = Uint8List(_lutSize);
  // encLut at tmLut: tone map and encode in one lookup where no texture colour divides in between.
  final Uint8List tmEncLut = Uint8List(_lutSize);
  double lutGain = 1;
  // Mean linear colour of the material's texture, per channel (0 = untextured): each channel of the
  // vertex colour is the tone mapped light at that texel value divided by it, so tex(sRGB) * v ~
  // encode(tonemap(tex * light)) at the texture's own colour. Per channel, not one luminance: a tone map
  // desaturates a bright orange (its red saturates first) and a grey stand-in would keep the textured
  // parts saturated while untextured parts of the same colour go pale. With vKey, each vertex uses the
  // texture's colour around it (_Prim.key) instead of the mean.
  double texM = 0, texMR = 0, texMG = 0, texMB = 0;
  // The primitive's per-vertex key, metalness and roughness (_Prim.key/metal/rough) when it is drawn with its
  // own material and no override replaces them; null otherwise.
  Float32List? vKey, vMet, vRough;
  // Studio environment (linear), set per paint.
  double envFR = 0, envFG = 0, envFB = 0, envHR = 1, envHG = 1, envHB = 1, envSR = 1, envSG = 1, envSB = 1;
  double sbR = 1, sbG = 1, sbB = 1, sbW = 0.14;
  final Float64List sbC = Float64List(8);
  int sbN = 0;
  bool lutTone = true, lutAces = false;
  double lutExposure = -1;
  // Opaque white: BlendMode.modulate of it with the vertex colours is the vertex colours, whichever of the
  // two a backend treats as source (Skia and Impeller have disagreed on that for drawVertices).
  final Paint plain = Paint()..color = const Color(0xFFFFFFFF);
  final Paint _gainPaint = Paint()..filterQuality = FilterQuality.none;
  final Int32List _poly = Int32List(4);
  final Float64List _planes = Float64List(6 * 16);
  final Int32List _straddle = Int32List(16);

  /// Sort tag of a triangle whose instance straddles some ordering planes: a plane counts only when
  /// all three corners are on the camera's side (what keeps the ordering exact for big triangles).
  int _countKey(int texBase, int base, int ns, int a, int b, int c) {
    var n = base;
    final pl = _planes;
    final ax = vx[a], ay = vy[a], az = vz[a], bx = vx[b], by = vy[b], bz = vz[b];
    final cx = vx[c], cy = vy[c], cz = vz[c];
    for (var s = 0; s < ns; s++) {
      final k = _straddle[s] * 6;
      final nx = pl[k], ny = pl[k + 1], nz = pl[k + 2], d = pl[k + 3];
      if (nx * ax + ny * ay + nz * az > d && nx * bx + ny * by + nz * bz > d && nx * cx + ny * cy + nz * cz > d) n++;
    }
    return texBase | ((n > 15 ? 15 : n) << 24);
  }
  final Int32List _tri = Int32List(3);
  int frame = 0;
  int lastDrawn = 0, lastCalls = 0;

  // Per-instance lighting constants (set before the triangle loop).
  double n00 = 1, n01 = 0, n02 = 0, n10 = 0, n11 = 1, n12 = 0, n20 = 0, n21 = 0, n22 = 1;
  double lkx = 0, lky = 0, lkz = 1, lfx = 0, lfy = 0, lfz = 1, upx = 0, upy = 1, upz = 0;
  double keyR = 1, keyG = 1, keyB = 1, fillR = 0, fillG = 0, fillB = 0;
  double skyR = 1, skyG = 1, skyB = 1, gndR = 0, gndG = 0, gndB = 0;
  double rimR = 0, rimG = 0, rimB = 0, specI = 0.6, reflI = 1;
  // Material.
  double albR = 1, albG = 1, albB = 1, albA = 1, dif = 1, f0R = .04, f0G = .04, f0B = .04;
  double emR = 0, emG = 0, emB = 0, shin = 32, shinNorm = 1, rough = 1, ccShin = 0, ccAmount = 0, specScale = 1;
  bool unlit = false, twoSided = false;
  bool lKey = true, lFill = true, lSpec = true, lRefl = true;
  Float32List? vcol;

  void computeGlobals(MeshScene scene) {
    _rootTmp.setRange(0, 16, scene.root.storage);
    final order = m._order;
    final parent = m._nodeParent;
    final local = scene._local;
    final hidden = scene._hidden;
    for (var oi = 0; oi < order.length; oi++) {
      final i = order[oi];
      final p = parent[i];
      if (p < 0) {
        _mul(globals, i * 16, _rootTmp, 0, local, i * 16);
        visible[i] = hidden[i] == 0 ? 1 : 0;
      } else {
        _mul(globals, i * 16, globals, p * 16, local, i * 16);
        visible[i] = (hidden[i] == 0 && visible[p] == 1) ? 1 : 0;
      }
    }
  }

  void computeView(MeshCamera c) {
    var fx = c.targetX - c.eyeX, fy = c.targetY - c.eyeY, fz = c.targetZ - c.eyeZ;
    var l = math.sqrt(fx * fx + fy * fy + fz * fz);
    if (l < 1e-12) {
      fx = 0;
      fy = 0;
      fz = -1;
      l = 1;
    }
    fx /= l;
    fy /= l;
    fz /= l;
    var ux = c.upX, uy = c.upY, uz = c.upZ;
    // side = f x up
    var rx = fy * uz - fz * uy, ry = fz * ux - fx * uz, rz = fx * uy - fy * ux;
    var rl = math.sqrt(rx * rx + ry * ry + rz * rz);
    if (rl < 1e-6) {
      // Looking straight along up: pick another up.
      ux = 0;
      uy = 0;
      uz = fy > 0 ? 1 : -1;
      rx = fy * uz - fz * uy;
      ry = fz * ux - fx * uz;
      rz = fx * uy - fy * ux;
      rl = math.sqrt(rx * rx + ry * ry + rz * rz);
      if (rl < 1e-9) rl = 1;
    }
    rx /= rl;
    ry /= rl;
    rz /= rl;
    // true up = side x f
    final tx = ry * fz - rz * fy, ty = rz * fx - rx * fz, tz = rx * fy - ry * fx;
    final v = view;
    v[0] = rx;
    v[4] = ry;
    v[8] = rz;
    v[1] = tx;
    v[5] = ty;
    v[9] = tz;
    v[2] = -fx;
    v[6] = -fy;
    v[10] = -fz;
    v[3] = 0;
    v[7] = 0;
    v[11] = 0;
    v[12] = -(rx * c.eyeX + ry * c.eyeY + rz * c.eyeZ);
    v[13] = -(tx * c.eyeX + ty * c.eyeY + tz * c.eyeZ);
    v[14] = fx * c.eyeX + fy * c.eyeY + fz * c.eyeZ;
    v[15] = 1;
  }

  void _buildLut(double exposure, bool tone, double gain, bool aces) {
    lutExposure = exposure;
    lutTone = tone;
    lutGain = gain;
    lutAces = aces;
    // Tone map, linear in -> linear out, indexed by sqrt(x) * 1024 (x < 16).
    for (var i = 0; i < _lutSize; i++) {
      final s = i / 1024.0;
      var x = s * s * exposure;
      if (tone && aces) {
        // Filament's ACES legacy as the Swift ports' SceneKit modifier writes it: the curve of Stephen
        // Hill's RRT + ODT fit, applied per channel between its colour matrices (see _rgb), which carry
        // the exposure and the 1 / 0.6 boost; no upper clamp here, the matrices may still pull it down.
        x = s * s;
        x = (x * (x + 0.0245786) - 0.000090537) / (x * (0.983729 * x + 0.4329510) + 0.238081);
        tmLut[i] = x < 0 ? 0 : x;
        continue;
      }
      if (tone) {
        // ACES fit (Narkowicz) without the 0.6 pre-scale, as Filament's ACES_LEGACY.
        x = (x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14);
      }
      if (x < 0) x = 0;
      if (tone && x > 1) x = 1;
      tmLut[i] = x;
    }
    // sRGB encode of a linear value in 0..4 (above 1 the curve continues: a textured vertex may brighten
    // its texture), indexed by sqrt(y) * 2048, divided by the layer gain.
    for (var i = 0; i < _lutSize; i++) {
      final s = i / 2048.0;
      final y = s * s;
      final e = y <= 0.0031308 ? 12.92 * y : 1.055 * math.pow(y, 1 / 2.4) - 0.055;
      encLut[i] = (e * 255 / gain + 0.5).clamp(0, 255).toInt();
    }
    for (var i = 0; i < _lutSize; i++) {
      tmEncLut[i] = _enc(tmLut[i]);
    }
  }

  /// _enc(_tm(x)).
  @pragma('vm:prefer-inline')
  int _tmEnc(double x) {
    if (x <= 0) return 0;
    var i = (math.sqrt(x) * 1024).toInt();
    if (i >= _lutSize) i = _lutSize - 1;
    return tmEncLut[i];
  }

  @pragma('vm:prefer-inline')
  double _tm(double x) {
    if (x <= 0) return 0;
    var i = (math.sqrt(x) * 1024).toInt();
    if (i >= _lutSize) i = _lutSize - 1;
    return tmLut[i];
  }

  @pragma('vm:prefer-inline')
  int _enc(double y) {
    if (y <= 0) return 0;
    var i = (math.sqrt(y) * 2048).toInt();
    if (i >= _lutSize) i = _lutSize - 1;
    return encLut[i];
  }

  /// Tone maps linear [r], [g], [b], divides each channel by [dr], [dg], [db] (a texture's mean colour,
  /// or 1) and encodes the result: 0x00RRGGBB.
  @pragma('vm:prefer-inline')
  int _rgb(double r, double g, double b, double dr, double dg, double db) {
    if (!lutAces) return (_enc(_tm(r) / dr) << 16) | (_enc(_tm(g) / dg) << 8) | _enc(_tm(b) / db);
    final e = lutExposure / 0.6;
    r *= e;
    g *= e;
    b *= e;
    final ar = _tm(0.59719 * r + 0.35458 * g + 0.04823 * b);
    final ag = _tm(0.07600 * r + 0.90834 * g + 0.01566 * b);
    final ab = _tm(0.02840 * r + 0.13383 * g + 0.83777 * b);
    var or = 1.60475 * ar - 0.53108 * ag - 0.07367 * ab;
    var og = -0.10208 * ar + 1.10813 * ag - 0.00605 * ab;
    var ob = -0.00327 * ar - 0.07276 * ag + 1.07602 * ab;
    if (or > 1) or = 1;
    if (og > 1) og = 1;
    if (ob > 1) ob = 1;
    return (_enc(or / dr) << 16) | (_enc(og / dg) << 8) | _enc(ob / db);
  }

  double eR = 0, eG = 0, eB = 0, emAddR = 0, emAddG = 0, emAddB = 0, ccRough = 0.03;

  /// The studio environment seen along a reflected ray (ry: world-up component, rxv: view-space x),
  /// blurred by [rough], into eR/eG/eB.
  @pragma('vm:prefer-inline')
  void _env(double ry, double rxv, double rough) {
    final te = 0.5 + 0.5 * ry / (ry.abs() + 0.04 + rough * 1.1);
    eR = envFR + (envSR - envFR) * te;
    eG = envFG + (envSG - envFG) * te;
    eB = envFB + (envSB - envFB) * te;
    // Bright horizon band, widened (and dimmed to keep its energy) by roughness.
    final hw = 0.16 + rough * 0.9;
    final hd = ry / hw;
    if (hd > -1 && hd < 1) {
      final hb = (1 - hd * hd) * 0.16 / hw;
      eR += envHR * hb;
      eG += envHG * hb;
      eB += envHB * hb;
    }
    if (sbN > 0 && ry > -0.35) {
      final sw = sbW + rough * 0.7;
      final up = ry > 0 ? 1.0 : (ry + 0.35) / 0.35;
      var bsum = 0.0;
      for (var k = 0; k < sbN; k++) {
        final d = (rxv - sbC[k]) / sw;
        if (d > -1 && d < 1) bsum += (1 - d * d);
      }
      bsum *= up * sbW / sw;
      eR += sbR * bsum;
      eG += sbG * bsum;
      eB += sbB * bsum;
    }
  }

  /// Lights instance vertex [gv] (local index [lv]) into col[gv].
  void _light(int gv, int lv, Float32List nrm) {
    final o = lv * 3;
    final lx = nrm[o], ly = nrm[o + 1], lz = nrm[o + 2];
    var nx = n00 * lx + n10 * ly + n20 * lz;
    var ny = n01 * lx + n11 * ly + n21 * lz;
    var nz = n02 * lx + n12 * ly + n22 * lz;
    var nl = nx * nx + ny * ny + nz * nz;
    if (nl > 0) {
      nl = 1 / math.sqrt(nl);
      nx *= nl;
      ny *= nl;
      nz *= nl;
    }
    var cr = albR, cg = albG, cb = albB, ca = albA;
    final vc = vcol;
    var occ = 1.0;
    if (vc != null) {
      final q = lv * 4;
      cr *= vc[q];
      cg *= vc[q + 1];
      cb *= vc[q + 2];
      ca *= vc[q + 3];
      // COLOR_0 often bakes occlusion or a falloff: let it dim reflections too, not only the albedo.
      occ = 0.2126 * vc[q] + 0.7152 * vc[q + 1] + 0.0722 * vc[q + 2];
      if (occ > 1) occ = 1;
    }
    final vm = vMet;
    if (vm != null) {
      _metal(vm[lv]);
      _rough(vRough![lv]);
    }
    double outR, outG, outB;
    if (unlit) {
      outR = cr + emR;
      outG = cg + emG;
      outB = cb + emB;
    } else {
      // View vector: from the vertex to the eye (the eye is the view-space origin).
      var px = -vx[gv], py = -vy[gv], pz = -vz[gv];
      var pl = px * px + py * py + pz * pz;
      if (pl > 0) {
        pl = 1 / math.sqrt(pl);
        px *= pl;
        py *= pl;
        pz *= pl;
      }
      var nv = nx * px + ny * py + nz * pz;
      if (nv < 0 && twoSided) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
        nv = -nv;
      }
      if (nv < 0) nv = 0;
      final nUp = nx * upx + ny * upy + nz * upz;
      // Hemisphere ambient.
      final t = nUp * 0.5 + 0.5;
      var ir = gndR + (skyR - gndR) * t, ig = gndG + (skyG - gndG) * t, ib = gndB + (skyB - gndB) * t;
      var sr = 0.0, sg = 0.0, sb = 0.0;
      final dk = lKey ? nx * lkx + ny * lky + nz * lkz : 0.0;
      if (dk > 0) {
        ir += keyR * dk;
        ig += keyG * dk;
        ib += keyB * dk;
        final hx = lkx + px, hy = lky + py, hz = lkz + pz;
        final hl = hx * hx + hy * hy + hz * hz;
        if (lSpec && hl > 0) {
          final nh = (nx * hx + ny * hy + nz * hz) / math.sqrt(hl);
          if (nh > 0) {
            var sp = nh / (shin - shin * nh + nh) * shinNorm;
            if (ccAmount > 0) sp += ccAmount * nh / (ccShin - ccShin * nh + nh) * (ccShin + 8) * 0.04;
            sp *= dk;
            sr += keyR * sp;
            sg += keyG * sp;
            sb += keyB * sp;
          }
        }
      }
      final df = lFill ? nx * lfx + ny * lfy + nz * lfz : 0.0;
      if (df > 0) {
        ir += fillR * df;
        ig += fillG * df;
        ib += fillB * df;
        final hx = lfx + px, hy = lfy + py, hz = lfz + pz;
        final hl = hx * hx + hy * hy + hz * hz;
        if (lSpec && hl > 0) {
          final nh = (nx * hx + ny * hy + nz * hz) / math.sqrt(hl);
          if (nh > 0) {
            final sp = nh / (shin - shin * nh + nh) * shinNorm * df;
            sr += fillR * sp;
            sg += fillG * sp;
            sb += fillB * sp;
          }
        }
      }
      // Fresnel (Schlick).
      final fm = 1 - nv;
      final f2 = fm * fm;
      final f5 = f2 * f2 * fm;
      final rough2 = 1 - rough;
      final fw = f5 * rough2 * rough2;
      final fr = f0R + (1 - f0R) * fw, fg = f0G + (1 - f0G) * fw, fb = f0B + (1 - f0B) * fw;
      // Studio environment along the mirrored view ray R = 2(n.v)n - v: dark floor below, bright horizon,
      // sky above (world up), plus vertical softbox strips fixed to the camera (view-space R.x), all
      // blurred by roughness. This is what makes chrome read as chrome (bands on a cylinder).
      var er = 0.0, eg = 0.0, eb = 0.0;
      final ry = 2 * nv * nUp - (px * upx + py * upy + pz * upz);
      final rxv = 2 * nv * nx - px;
      if (lRefl) {
        _env(ry, rxv, rough);
        er = eR * reflI;
        eg = eG * reflI;
        eb = eB * reflI;
      }
      if (lRefl && ccAmount > 0) {
        // Clearcoat: a second, sharp reflection of the studio over everything (glaze, lacquer, car paint).
        _env(ry, rxv, ccRough);
        final k = ccAmount * (0.04 + 0.96 * f5) * reflI;
        emAddR = eR * k;
        emAddG = eG * k;
        emAddB = eB * k;
      } else {
        emAddR = 0;
        emAddG = 0;
        emAddB = 0;
      }
      final rim = f2 * fm;
      final ss = specI * specScale;
      outR = cr * dif * ir + ((sr * ss + er) * fr + rimR * rim + emAddR) * occ + emR;
      outG = cg * dif * ig + ((sg * ss + eg) * fg + rimG * rim + emAddG) * occ + emG;
      outB = cb * dif * ib + ((sb * ss + eb) * fb + rimB * rim + emAddB) * occ + emB;
    }
    var a = (ca * 255 + 0.5).toInt();
    if (a > 255) a = 255;
    if (a < 0) a = 0;
    if (texM > 0) {
      var mr = texMR, mg = texMG, mb = texMB;
      final k = vKey;
      if (k != null) {
        final q = lv * 3;
        mr = k[q];
        mg = k[q + 1];
        mb = k[q + 2];
      }
      col[gv] = (a << 24) | _rgb(outR * mr, outG * mg, outB * mb, mr, mg, mb);
    } else if (!lutAces) {
      col[gv] = (a << 24) | (_tmEnc(outR) << 16) | (_tmEnc(outG) << 8) | _tmEnc(outB);
    } else {
      col[gv] = (a << 24) | _rgb(outR, outG, outB, 1, 1, 1);
    }
  }

  @pragma('vm:prefer-inline')
  void _metal(double met) {
    dif = 1 - met;
    f0R = 0.04 + (albR - 0.04) * met;
    f0G = 0.04 + (albG - 0.04) * met;
    f0B = 0.04 + (albB - 0.04) * met;
  }

  @pragma('vm:prefer-inline')
  void _rough(double rr) {
    final r = rr < 0.03 ? 0.03 : rr;
    rough = r;
    final a = r * r;
    var s = 2 / (a * a) - 2;
    if (s < 1) s = 1;
    if (s > 2048) s = 2048;
    shin = s;
    // Normalised Blinn-Phong relative to Lambert ((n+8)/8), capped so per-vertex peaks do not blow out.
    shinNorm = (s + 8) / 8;
    if (shinNorm > 24) shinNorm = 24;
  }

  void _setMaterial(MeshScene scene, int mi) {
    final mt = m._mats[mi];
    final oc = scene._matColor;
    final textured = mt.tex >= 0;
    final base = scene._matBase;
    final hasBase = !base[mi * 4].isNaN;
    final fr0 = hasBase ? base[mi * 4] : mt.r, fg0 = hasBase ? base[mi * 4 + 1] : mt.g;
    final fb0 = hasBase ? base[mi * 4 + 2] : mt.b, fa0 = hasBase ? base[mi * 4 + 3] : mt.a;
    final br = fr0 * oc[mi * 4], bg = fg0 * oc[mi * 4 + 1], bb = fb0 * oc[mi * 4 + 2];
    albR = br;
    albG = bg;
    albB = bb;
    albA = fa0 * oc[mi * 4 + 3];
    unlit = mt.unlit;
    twoSided = mt.doubleSided;
    texM = (textured && !mt.unlit) ? mt.texMean : 0;
    texMR = mt.texMeanR;
    texMG = mt.texMeanG;
    texMB = mt.texMeanB;
    final mo = scene._matMetal[mi];
    final met = mo.isNaN ? mt.metallic : mo.clamp(0.0, 1.0);
    // (A textured metal's colour is in the texture, which multiplies the whole vertex colour later.)
    _metal(met);
    final ro = scene._matRough[mi];
    _rough(ro.isNaN ? mt.roughness : ro.clamp(0.0, 1.0));
    specScale = mt.specBoost;
    ccAmount = mt.clearcoat;
    if (ccAmount > 0) {
      final cr = mt.clearcoatRoughness < 0.03 ? 0.03 : mt.clearcoatRoughness;
      final ca = cr * cr;
      var cs = 2 / (ca * ca) - 2;
      if (cs < 1) cs = 1;
      if (cs > 512) cs = 512;
      ccShin = cs;
      ccRough = cr;
    }
    if (scene._matEmissiveSet[mi] == 1) {
      emR = mt.er + scene._matEmissive[mi * 3];
      emG = mt.eg + scene._matEmissive[mi * 3 + 1];
      emB = mt.eb + scene._matEmissive[mi * 3 + 2];
    } else {
      emR = mt.er;
      emG = mt.eg;
      emB = mt.eb;
    }
    if (mt.emTex >= 0) {
      // The emissive map is added in its own pass (factor x map), not spread over the whole surface.
      emR = 0;
      emG = 0;
      emB = 0;
    }
  }

  void _grow(int needV, int needC) {
    if (needV > vCap) {
      final n = math.max(needV, vCap + (vCap >> 1));
      Float32List gf(Float32List a, int len) => Float32List(len)..setRange(0, a.length, a);
      vx = gf(vx, n);
      vy = gf(vy, n);
      vz = gf(vz, n);
      sx = gf(sx, n);
      sy = gf(sy, n);
      uv = gf(uv, 2 * n);
      col = Int32List(n)..setRange(0, col.length, col);
      stamp = Int32List(n)..setRange(0, stamp.length, stamp);
      vCap = n;
    }
    if (needC > cCap) {
      final n = math.max(needC, cCap + (cCap >> 1));
      candV = Int32List(3 * n)..setRange(0, candV.length, candV);
      candTex = Int32List(n)..setRange(0, candTex.length, candTex);
      candDepth = Float32List(n)..setRange(0, candDepth.length, candDepth);
      keys = Uint32List(n);
      keys2 = Uint32List(n);
      ord = Int32List(n);
      ord2 = Int32List(n);
      outPos = Float32List(6 * n);
      outUv = Float32List(6 * n);
      outCol = Int32List(3 * n);
      cCap = n;
    }
  }

  void paint(Canvas canvas, Rect viewport, MeshScene scene, MeshCamera cam, MeshLighting L) {
    frame++;
    final tGain = (L.textureGain < 1 || !m._drawsTextures) ? 1.0 : L.textureGain;
    final aces = L.toneMap && L.filamentAces;
    if (lutExposure != L.exposure || lutTone != L.toneMap || lutGain != tGain || lutAces != aces) {
      _buildLut(L.exposure, L.toneMap, tGain, aces);
    }
    computeGlobals(scene);
    computeView(cam);
    final v = view;
    // Lights into view space (direction towards the light).
    var kx = -L.keyDirX, ky = -L.keyDirY, kz = -L.keyDirZ;
    var kl = math.sqrt(kx * kx + ky * ky + kz * kz);
    if (kl == 0) kl = 1;
    kx /= kl;
    ky /= kl;
    kz /= kl;
    lkx = v[0] * kx + v[4] * ky + v[8] * kz;
    lky = v[1] * kx + v[5] * ky + v[9] * kz;
    lkz = v[2] * kx + v[6] * ky + v[10] * kz;
    var fx = -L.fillDirX, fy = -L.fillDirY, fz = -L.fillDirZ;
    var fl = math.sqrt(fx * fx + fy * fy + fz * fz);
    if (fl == 0) fl = 1;
    fx /= fl;
    fy /= fl;
    fz /= fl;
    lfx = v[0] * fx + v[4] * fy + v[8] * fz;
    lfy = v[1] * fx + v[5] * fy + v[9] * fz;
    lfz = v[2] * fx + v[6] * fy + v[10] * fz;
    // World +Y in view space.
    upx = v[4];
    upy = v[5];
    upz = v[6];
    keyR = _srgbToLinear(L.keyColor.r) * L.keyIntensity;
    keyG = _srgbToLinear(L.keyColor.g) * L.keyIntensity;
    keyB = _srgbToLinear(L.keyColor.b) * L.keyIntensity;
    fillR = _srgbToLinear(L.fillColor.r) * L.fillIntensity;
    fillG = _srgbToLinear(L.fillColor.g) * L.fillIntensity;
    fillB = _srgbToLinear(L.fillColor.b) * L.fillIntensity;
    skyR = _srgbToLinear(L.skyColor.r) * L.ambientIntensity;
    skyG = _srgbToLinear(L.skyColor.g) * L.ambientIntensity;
    skyB = _srgbToLinear(L.skyColor.b) * L.ambientIntensity;
    gndR = _srgbToLinear(L.groundColor.r) * L.ambientIntensity;
    gndG = _srgbToLinear(L.groundColor.g) * L.ambientIntensity;
    gndB = _srgbToLinear(L.groundColor.b) * L.ambientIntensity;
    rimR = _srgbToLinear(L.rimColor.r) * L.rimIntensity;
    rimG = _srgbToLinear(L.rimColor.g) * L.rimIntensity;
    rimB = _srgbToLinear(L.rimColor.b) * L.rimIntensity;
    specI = L.specularIntensity;
    reflI = L.reflectionIntensity;
    // Terms whose light is off add exactly nothing: skip them.
    lKey = keyR != 0 || keyG != 0 || keyB != 0;
    lFill = fillR != 0 || fillG != 0 || fillB != 0;
    lSpec = specI != 0;
    lRefl = reflI != 0;
    // Studio environment: given colours, else derived from the hemisphere so older tuning carries over.
    final ef = L.envFloorColor, eh = L.envHorizonColor, es = L.envSkyColor;
    if (ef != null) {
      envFR = _srgbToLinear(ef.r);
      envFG = _srgbToLinear(ef.g);
      envFB = _srgbToLinear(ef.b);
    } else {
      envFR = _srgbToLinear(L.groundColor.r) * 0.3;
      envFG = _srgbToLinear(L.groundColor.g) * 0.3;
      envFB = _srgbToLinear(L.groundColor.b) * 0.3;
    }
    final skl = _srgbToLinear(L.skyColor.r), skg = _srgbToLinear(L.skyColor.g), skb = _srgbToLinear(L.skyColor.b);
    if (eh != null) {
      envHR = _srgbToLinear(eh.r);
      envHG = _srgbToLinear(eh.g);
      envHB = _srgbToLinear(eh.b);
    } else {
      envHR = (skl + 1) * 0.6;
      envHG = (skg + 1) * 0.6;
      envHB = (skb + 1) * 0.6;
    }
    if (es != null) {
      envSR = _srgbToLinear(es.r);
      envSG = _srgbToLinear(es.g);
      envSB = _srgbToLinear(es.b);
    } else {
      envSR = skl * 0.5;
      envSG = skg * 0.5;
      envSB = skb * 0.5;
    }
    sbR = _srgbToLinear(L.softboxColor.r) * L.softboxIntensity;
    sbG = _srgbToLinear(L.softboxColor.g) * L.softboxIntensity;
    sbB = _srgbToLinear(L.softboxColor.b) * L.softboxIntensity;
    sbW = L.softboxWidth <= 0.01 ? 0.01 : L.softboxWidth;
    sbN = L.softboxIntensity > 0 ? math.min(L.softboxCenters.length, 8) : 0;
    for (var k = 0; k < sbN; k++) {
      sbC[k] = L.softboxCenters[k];
    }

    final near = cam.near > 1e-5 ? cam.near : 1e-5;
    final far = cam.far > near ? cam.far : near * 2;
    final k = 0.5 * viewport.height / math.tan(cam.fovYDegrees.clamp(1.0, 179.0) * math.pi / 360);
    final cx = viewport.center.dx, cy = viewport.center.dy;
    final left = viewport.left, right = viewport.right, top = viewport.top, bottom = viewport.bottom;

    // Side planes of the view frustum through the eye: x + cL z = 0 etc., inside positive; n* normalise them.
    final cL = (left - cx) / k, cR = (right - cx) / k, cT = (cy - top) / k, cB = (bottom - cy) / k;
    final nL = 1 / math.sqrt(1 + cL * cL), nR = 1 / math.sqrt(1 + cR * cR);
    final nT = 1 / math.sqrt(1 + cT * cT), nB = 1 / math.sqrt(1 + cB * cB);
    var nc = 0; // candidates
    var extra = m._vertexCount; // next free vertex slot for clipped vertices
    final mv = _mv;
    final g = globals;

    // Ordering planes. A triangle wholly on the camera's side of a flat part's plane can never be hidden
    // by that part, and one that hides another is on the camera's side of every such plane the other is
    // — so "how many planes is it in front of" is a safe first sort key. It fixes what a centroid sort
    // gets wrong: a screen over glass, labels on a disc, a floor under the objects standing on it.
    var np = 0;
    final pl = _planes;
    for (var k = 0; k < m._plInst.length; k++) {
      final pi = m._plInst[k];
      final node = m._instNode[pi];
      if (visible[node] == 0) continue;
      _mul(mv, 0, v, 0, g, node * 16);
      final q = k * 6;
      final lp = m._plLocal;
      final px = mv[0] * lp[q] + mv[4] * lp[q + 1] + mv[8] * lp[q + 2] + mv[12];
      final py = mv[1] * lp[q] + mv[5] * lp[q + 1] + mv[9] * lp[q + 2] + mv[13];
      final pz = mv[2] * lp[q] + mv[6] * lp[q + 1] + mv[10] * lp[q + 2] + mv[14];
      // Normal through the inverse transpose (cofactors).
      final a0 = mv[0], a1 = mv[1], a2 = mv[2], a4 = mv[4], a5 = mv[5], a6 = mv[6], a8 = mv[8], a9 = mv[9], a10 = mv[10];
      final lx = lp[q + 3], ly = lp[q + 4], lz = lp[q + 5];
      var nx = (a5 * a10 - a6 * a9) * lx + (a2 * a9 - a1 * a10) * ly + (a1 * a6 - a2 * a5) * lz;
      var ny = (a6 * a8 - a4 * a10) * lx + (a0 * a10 - a2 * a8) * ly + (a2 * a4 - a0 * a6) * lz;
      var nz = (a4 * a9 - a5 * a8) * lx + (a1 * a8 - a0 * a9) * ly + (a0 * a5 - a1 * a4) * lz;
      final nl = math.sqrt(nx * nx + ny * ny + nz * nz);
      if (nl == 0) continue;
      nx /= nl;
      ny /= nl;
      nz /= nl;
      final d = nx * px + ny * py + nz * pz;
      final sc = math.sqrt(math.max(a0 * a0 + a1 * a1 + a2 * a2, math.max(a4 * a4 + a5 * a5 + a6 * a6, a8 * a8 + a9 * a9 + a10 * a10)));
      final eps = m._plSize[k] * sc * 2e-3;
      if (d.abs() < eps) continue; // camera (nearly) in the plane
      final sgn = d < 0 ? 1.0 : -1.0; // the camera (origin) gives n.0 - d = -d
      pl[np * 6] = nx * sgn;
      pl[np * 6 + 1] = ny * sgn;
      pl[np * 6 + 2] = nz * sgn;
      pl[np * 6 + 3] = d * sgn + eps; // camera side: n.x - d > 0 (beyond a small tolerance)
      pl[np * 6 + 4] = m._plSkipSelf[k] == 1 ? pi.toDouble() : -1;
      np++;
    }

    for (var ii = 0; ii < m._instNode.length; ii++) {
      final node = m._instNode[ii];
      if (visible[node] == 0) continue;
      final prim = m._prims[m._instPrim[ii]];
      final ov = scene._instMat[ii];
      final mi = ov >= 0 ? ov : prim.material;
      if (uvMat[ii] != mi) {
        // A swapped material draws from another image: its coordinates replace the instance's.
        m._instUv(ii, mi, uv, m._instVOff[ii] * 2);
        uvMat[ii] = mi;
      }
      final mt = m._mats[mi];
      final baseA = scene._matBase[mi * 4 + 3];
      final effA = (baseA.isNaN ? mt.a : baseA) * scene._matColor[mi * 4 + 3];
      if (effA <= 0.002) continue;
      final vOff = m._instVOff[ii];
      _mul(mv, 0, v, 0, g, node * 16);
      final a0 = mv[0], a1 = mv[1], a2 = mv[2], a4 = mv[4], a5 = mv[5], a6 = mv[6];
      final a8 = mv[8], a9 = mv[9], a10 = mv[10], a12 = mv[12], a13 = mv[13], a14 = mv[14];
      // Whole instance outside the view (behind the near plane, past the far one or off a side): every one
      // of its triangles would be culled below, so skip its transform too. Morphing ones move off their bounds.
      if (scene._weights[node] == null || prim.tPos.isEmpty) {
        final bx = a0 * prim.bcx + a4 * prim.bcy + a8 * prim.bcz + a12;
        final by = a1 * prim.bcx + a5 * prim.bcy + a9 * prim.bcz + a13;
        final bz = a2 * prim.bcx + a6 * prim.bcy + a10 * prim.bcz + a14;
        final r = prim.brad *
                math.sqrt(math.max(a0 * a0 + a1 * a1 + a2 * a2, math.max(a4 * a4 + a5 * a5 + a6 * a6, a8 * a8 + a9 * a9 + a10 * a10))) *
                1.001 +
            1e-6;
        if (bz - r > -near ||
            bz + r < -far ||
            (bx + cL * bz) * nL < -r ||
            (-bx - cR * bz) * nR < -r ||
            (-by - cT * bz) * nT < -r ||
            (by - cB * bz) * nB < -r) {
          continue;
        }
      }
      var base = 0, ns = 0;
      if (np > 0) {
        final bx = a0 * prim.bcx + a4 * prim.bcy + a8 * prim.bcz + a12;
        final by = a1 * prim.bcx + a5 * prim.bcy + a9 * prim.bcz + a13;
        final bz = a2 * prim.bcx + a6 * prim.bcy + a10 * prim.bcz + a14;
        final sc = math.sqrt(math.max(a0 * a0 + a1 * a1 + a2 * a2, math.max(a4 * a4 + a5 * a5 + a6 * a6, a8 * a8 + a9 * a9 + a10 * a10)));
        final rad = prim.brad * sc;
        for (var k = 0; k < np; k++) {
          if (pl[k * 6 + 4] == ii) continue;
          final sd = pl[k * 6] * bx + pl[k * 6 + 1] * by + pl[k * 6 + 2] * bz - pl[k * 6 + 3];
          if (sd > rad) {
            base++;
          } else if (sd >= -rad) {
            _straddle[ns++] = k;
          }
        }
      }
      // Cofactors of the upper 3x3 (= det * inverse transpose): normals stay perpendicular under
      // non-uniform scale. Rows of the inverse transpose, written as _light's n<col><row>.
      final c00 = a5 * a10 - a6 * a9, c01 = a6 * a8 - a4 * a10, c02 = a4 * a9 - a5 * a8;
      final c10 = a2 * a9 - a1 * a10, c11 = a0 * a10 - a2 * a8, c12 = a1 * a8 - a0 * a9;
      final c20 = a1 * a6 - a2 * a5, c21 = a2 * a4 - a0 * a6, c22 = a0 * a5 - a1 * a4;
      final det = a0 * c00 + a4 * c10 + a8 * c20;
      if (det == 0 || det.isNaN) continue;
      final sg = det < 0 ? -1.0 : 1.0;
      instFrame[ii] = frame;
      instSign[ii] = sg;
      instMat[ii] = mi;
      // n_view.x = c00*nx + c10*ny + c20*nz, etc.
      n00 = c00 * sg;
      n10 = c10 * sg;
      n20 = c20 * sg;
      n01 = c01 * sg;
      n11 = c11 * sg;
      n21 = c21 * sg;
      n02 = c02 * sg;
      n12 = c12 * sg;
      n22 = c22 * sg;

      // Morph targets.
      Float32List pos = prim.pos, nrm = prim.nrm;
      final w = scene._weights[node];
      if (w != null && prim.tPos.isNotEmpty) {
        var any = false;
        for (var t = 0; t < w.length; t++) {
          if (w[t].abs() > 1e-5) any = true;
        }
        if (any) {
          final mp = morphPos[ii] ??= Float32List(prim.pos.length);
          final mn = morphNrm[ii] ??= Float32List(prim.nrm.length);
          mp.setAll(0, prim.pos);
          var nrmChanged = false;
          for (var t = 0; t < w.length && t < prim.tPos.length; t++) {
            final wt = w[t];
            if (wt.abs() <= 1e-5) continue;
            final dp = prim.tPos[t];
            if (dp != null) {
              for (var q = 0; q < mp.length; q++) {
                mp[q] += wt * dp[q];
              }
            }
            final dn = prim.tNrm[t];
            if (dn != null) {
              if (!nrmChanged) mn.setAll(0, prim.nrm);
              nrmChanged = true;
              for (var q = 0; q < mn.length; q++) {
                mn[q] += wt * dn[q];
              }
            }
          }
          pos = mp;
          if (nrmChanged) nrm = mn;
        }
      }

      // Transform to view space and project.
      final vxl = vx, vyl = vy, vzl = vz, sxl = sx, syl = sy;
      final vc = prim.vCount;
      for (var q = 0; q < vc; q++) {
        final x = pos[q * 3], y = pos[q * 3 + 1], z = pos[q * 3 + 2];
        final ex = a0 * x + a4 * y + a8 * z + a12;
        final ey = a1 * x + a5 * y + a9 * z + a13;
        final ez = a2 * x + a6 * y + a10 * z + a14;
        final gv = vOff + q;
        vxl[gv] = ex;
        vyl[gv] = ey;
        vzl[gv] = ez;
        if (ez < -near) {
          final inv = k / -ez;
          sxl[gv] = cx + ex * inv;
          syl[gv] = cy - ey * inv;
        }
      }

      _setMaterial(scene, mi);
      vcol = prim.col;
      final own = mi == prim.material;
      vKey = own && texM > 0 ? prim.key : null;
      final noOverride = scene._matMetal[mi].isNaN && scene._matRough[mi].isNaN;
      vMet = own && noOverride && !mt.unlit ? prim.metal : null;
      vRough = vMet != null ? prim.rough : null;
      final blend = mt.blend || effA < 0.999 || prim.colAlpha;
      final dBias = 3 * scene._matDepthBias[mi]; // candDepth is the sum of three depths
      final texBase = (mt.drawTex < 0 ? 0xFFFFFF : mt.drawTex) | (blend ? 0x40000000 : 0);
      var texKey = texBase | ((base > 15 ? 15 : base) << 24);
      final cull = !mt.doubleSided;
      final idx = prim.idx;
      final fr = frame;
      final st = stamp;
      for (var q = 0; q < idx.length; q += 3) {
        final la = idx[q], lb = idx[q + 1], lc = idx[q + 2];
        final ga = vOff + la, gb = vOff + lb, gc = vOff + lc;
        final za = vzl[ga], zb = vzl[gb], zc = vzl[gc];
        final ina = za < -near, inb = zb < -near, inc = zc < -near;
        if (ina && inb && inc) {
          if (za < -far && zb < -far && zc < -far) continue;
          final xa = sxl[ga], xb = sxl[gb], xc = sxl[gc];
          if (xa < left && xb < left && xc < left) continue;
          if (xa > right && xb > right && xc > right) continue;
          final ya = syl[ga], yb = syl[gb], yc = syl[gc];
          if (ya < top && yb < top && yc < top) continue;
          if (ya > bottom && yb > bottom && yc > bottom) continue;
          final area = (xb - xa) * (yc - ya) - (xc - xa) * (yb - ya);
          if (area == 0) continue;
          if (cull && area * sg > 0) continue;
          if (ns > 0) texKey = _countKey(texBase, base, ns, ga, gb, gc);
          if (st[ga] != fr) {
            st[ga] = fr;
            _light(ga, la, nrm);
          }
          if (st[gb] != fr) {
            st[gb] = fr;
            _light(gb, lb, nrm);
          }
          if (st[gc] != fr) {
            st[gc] = fr;
            _light(gc, lc, nrm);
          }
          final c3 = nc * 3;
          candV[c3] = ga;
          candV[c3 + 1] = gb;
          candV[c3 + 2] = gc;
          candTex[nc] = texKey;
          candDepth[nc] = -(za + zb + zc) - dBias;
          nc++;
        } else if (ina || inb || inc) {
          // Partly behind the near plane: clip into one or two triangles.
          if (ns > 0) texKey = _countKey(texBase, base, ns, ga, gb, gc);
          if (st[ga] != fr) {
            st[ga] = fr;
            _light(ga, la, nrm);
          }
          if (st[gb] != fr) {
            st[gb] = fr;
            _light(gb, lb, nrm);
          }
          if (st[gc] != fr) {
            st[gc] = fr;
            _light(gc, lc, nrm);
          }
          _grow(extra + 4, nc + 3);
          final poly = _poly;
          var pn = 0;
          final tri = _tri;
          tri[0] = ga;
          tri[1] = gb;
          tri[2] = gc;
          for (var e = 0; e < 3; e++) {
            final p0 = tri[e], p1 = tri[e == 2 ? 0 : e + 1];
            final z0 = vz[p0], z1 = vz[p1];
            final in0 = z0 < -near, in1 = z1 < -near;
            if (in0) poly[pn++] = p0;
            if (in0 != in1) {
              final t = (-near - z0) / (z1 - z0);
              final nv = extra++;
              _lerpVertex(nv, p0, p1, t, k, cx, cy, -near);
              poly[pn++] = nv;
            }
          }
          for (var f = 1; f + 1 < pn; f++) {
            final pa = poly[0], pb = poly[f], pc = poly[f + 1];
            final xa = sx[pa], xb = sx[pb], xc = sx[pc];
            final ya = sy[pa], yb = sy[pb], yc = sy[pc];
            final area = (xb - xa) * (yc - ya) - (xc - xa) * (yb - ya);
            if (area == 0) continue;
            if (cull && area * sg > 0) continue;
            candV[nc * 3] = pa;
            candV[nc * 3 + 1] = pb;
            candV[nc * 3 + 2] = pc;
            candTex[nc] = texKey;
            candDepth[nc] = -(vz[pa] + vz[pb] + vz[pc]) - dBias;
            nc++;
          }
        }
      }
    }
    vcol = null;
    vKey = null;
    vMet = null;
    vRough = null;
    lastDrawn = nc;
    lastCalls = 0;
    if (nc == 0) return;

    // Sort: key = blend bit (21) | quantised depth, far first.
    var dMin = double.infinity, dMax = -double.infinity;
    final cd = candDepth;
    for (var i = 0; i < nc; i++) {
      final d = cd[i];
      if (d < dMin) dMin = d;
      if (d > dMax) dMax = d;
    }
    final range = dMax - dMin;
    final scale = range > 0 ? 131071.0 / range : 0.0;
    final ks = keys, ct = candTex, od = ord;
    final blendLast = scene.blendLast;
    for (var i = 0; i < nc; i++) {
      var q = ((dMax - cd[i]) * scale).toInt();
      if (q < 0) q = 0;
      if (q > 131071) q = 131071;
      final c = ct[i];
      ks[i] = q | (((c >> 24) & 15) << 17) | (blendLast && (c & 0x40000000) != 0 ? 0x200000 : 0);
      od[i] = i;
    }
    _radix(nc);

    // Emit runs of one texture.
    canvas.save();
    canvas.clipRect(viewport);
    // Textured vertices may brighten their texture up to textureGain: everything is drawn at 1/gain
    // (untextured vertices through the dimmed LUT) into an image at device resolution, which is drawn
    // once and then added on top (BlendMode.plus) at opacity gain - 1: in premultiplied colour exactly
    // gain x the mesh over the background. Only whole-image draws carry the gain. A saveLayer whose paint
    // carries it does not survive Impeller (iOS), which may hand a layer's paint to each draw inside it:
    // a ColorFilter.matrix layer came out without its gain (everything dimmed by 1/gain), and a plus layer
    // over the replayed picture added every depth-sorted triangle, hidden ones included (an X-ray).
    final dpr = ui.PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1.0;
    final xf = canvas.getTransform();
    final ctScale = math.max(math.sqrt(xf[0] * xf[0] + xf[1] * xf[1]), math.sqrt(xf[4] * xf[4] + xf[5] * xf[5]));
    var res = dpr * (ctScale > 0 ? ctScale : 1);
    final iw0 = viewport.width * res, ih0 = viewport.height * res;
    final big = math.max(iw0, ih0);
    if (big > 4096) res *= 4096 / big;
    final iw = math.max(1, (viewport.width * res).ceil()), ih = math.max(1, (viewport.height * res).ceil());
    final byLayer = tGain != 1 && L.gainByLayer;
    if (byLayer) {
      final gm = <double>[tGain, 0, 0, 0, 0, 0, tGain, 0, 0, 0, 0, 0, tGain, 0, 0, 0, 0, 0, 1, 0];
      canvas.saveLayer(viewport, Paint()..colorFilter = ColorFilter.matrix(gm));
    }
    final rec = tGain != 1 && !byLayer ? ui.PictureRecorder() : null;
    final dc = rec != null ? Canvas(rec) : canvas;
    if (rec != null) {
      dc.scale(res);
      dc.translate(-viewport.left, -viewport.top);
      dc.clipRect(viewport);
    }
    final o = ord;
    var run = 0;
    var runTex = -2;
    final op = outPos, ou = outUv, oc = outCol;
    final cv = candV;
    final sxl = sx, syl = sy, coll = col, uvl = uv;
    for (var i = 0; i < nc; i++) {
      final c = o[i];
      final tex = ct[c] & 0xFFFFFF;
      final t = tex == 0xFFFFFF ? -1 : tex;
      if (t != runTex) {
        if (run > 0) _flush(dc, runTex, run);
        run = 0;
        runTex = t;
      }
      final w0 = run * 3;
      for (var e = 0; e < 3; e++) {
        final gv = cv[c * 3 + e];
        final wi = w0 + e;
        op[wi * 2] = sxl[gv];
        op[wi * 2 + 1] = syl[gv];
        oc[wi] = coll[gv];
        if (t >= 0) {
          ou[wi * 2] = uvl[gv * 2];
          ou[wi * 2 + 1] = uvl[gv * 2 + 1];
        }
      }
      run++;
    }
    if (run > 0) _flush(dc, runTex, run);
    if (m._emUv != null) _emissivePass(dc, scene, near);
    if (rec != null) {
      final pic = rec.endRecording();
      final img = pic.toImageSync(iw, ih);
      pic.dispose();
      final src = Rect.fromLTWH(0, 0, iw.toDouble(), ih.toDouble());
      final dst = Rect.fromLTWH(viewport.left, viewport.top, iw / res, ih / res);
      _gainPaint
        ..blendMode = BlendMode.srcOver
        ..color = const Color(0xFFFFFFFF);
      canvas.drawImageRect(img, src, dst, _gainPaint);
      for (var extra = tGain - 1; extra > 0.002; extra -= 1) {
        _gainPaint
          ..blendMode = BlendMode.plus
          ..color = Color.fromRGBO(255, 255, 255, extra > 1 ? 1.0 : extra);
        canvas.drawImageRect(img, src, dst, _gainPaint);
      }
      img.dispose();
    }
    if (byLayer) canvas.restore();
    canvas.restore();
  }

  void _lerpVertex(int out, int a, int b, double t, double k, double cx, double cy, double zNear) {
    final x = vx[a] + (vx[b] - vx[a]) * t;
    final y = vy[a] + (vy[b] - vy[a]) * t;
    vx[out] = x;
    vy[out] = y;
    vz[out] = zNear;
    final inv = k / -zNear;
    sx[out] = cx + x * inv;
    sy[out] = cy - y * inv;
    uv[out * 2] = uv[a * 2] + (uv[b * 2] - uv[a * 2]) * t;
    uv[out * 2 + 1] = uv[a * 2 + 1] + (uv[b * 2 + 1] - uv[a * 2 + 1]) * t;
    final ca = col[a], cb = col[b];
    var c = 0;
    for (var s = 0; s < 32; s += 8) {
      final x0 = (ca >> s) & 255, x1 = (cb >> s) & 255;
      c |= ((x0 + (x1 - x0) * t).round() & 255) << s;
    }
    col[out] = c;
    stamp[out] = frame;
  }

  void _radix(int n) {
    final h = _hist;
    var src = ord, dst = ord2;
    var ks = keys, kd = keys2;
    for (var pass = 0; pass < 2; pass++) {
      final shift = pass * 11;
      h.fillRange(0, 2048, 0);
      for (var i = 0; i < n; i++) {
        h[(ks[i] >> shift) & 2047]++;
      }
      var sum = 0;
      for (var b = 0; b < 2048; b++) {
        final c = h[b];
        h[b] = sum;
        sum += c;
      }
      for (var i = 0; i < n; i++) {
        final key = ks[i];
        final p = h[(key >> shift) & 2047]++;
        dst[p] = src[i];
        kd[p] = key;
      }
      final ts = src;
      src = dst;
      dst = ts;
      final tk = ks;
      ks = kd;
      kd = tk;
    }
    // After two passes the sorted order is back in [ord].
  }

  void _flush(Canvas canvas, int tex, int run) {
    final n = run * 3;
    final pos = Float32List.sublistView(outPos, 0, n * 2);
    final cols = Int32List.sublistView(outCol, 0, n);
    if (tex >= 0) {
      final tx = m._texs[tex];
      final vtx = ui.Vertices.raw(VertexMode.triangles, pos,
          colors: cols, textureCoordinates: Float32List.sublistView(outUv, 0, n * 2));
      canvas.drawVertices(vtx, BlendMode.modulate, tx.paint!);
      vtx.dispose();
    } else {
      final vtx = ui.Vertices.raw(VertexMode.triangles, pos, colors: cols);
      canvas.drawVertices(vtx, BlendMode.modulate, plain);
      vtx.dispose();
    }
    lastCalls++;
  }
}
