import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'model.dart';
import 'magic_painter.dart';

/// Original Blender renders, masks and source fonts; no assembled potion images.
class RpgResources {
  RpgResources._(this.images, this.programs);
  final Map<String, ui.Image> images;
  final Map<String, ui.FragmentProgram> programs;
  static Future<RpgResources>? _cached;
  static RpgResources? _current;

  /// A resolved preload can paint the first frame without another microtask.
  static RpgResources? get current => _current;
  static bool get ready => _current != null;

  static Future<RpgResources> load() => _cached ??= _load();
  static Future<RpgResources> _load() async {
    for (final pair in const [
      ('RpgInventoryRegular', 'display-450.ttf'),
      ('RpgInventoryBold', 'display-700.ttf'),
      ('RpgInventoryIcons', 'icons.ttf'),
    ]) {
      await (FontLoader(
        pair.$1,
      )..addFont(rootBundle.load('$rpgInventoryAssetPath/${pair.$2}'))).load();
    }
    const kinds = ['round', 'hex', 'cone', 'drop', 'onion'];
    const icons = [
      'heart',
      'coin',
      'flame',
      'drop',
      'shield',
      'bolt',
      'star',
      'orb-heart',
      'orb-coin',
      'orb-flame',
      'orb-drop',
      'orb-attack',
      'orb-defense',
      'orb-magic',
    ];
    const tabs = ['you', 'talents', 'history', 'voyage', 'diary'];
    final names = [
      for (final kind in kinds) ...[
        'potions/$kind-glass.png',
        'potions/$kind-mask.png',
      ],
      for (final icon in icons) 'icons3d/$icon.png',
      for (final tab in tabs) ...['ui2d/tab-$tab.png', 'ui2d/tab-$tab-on.png'],
      'ui2d/backdrop.jpg',
      'ui2d/seal.png',
    ];
    final entries = await Future.wait(
      names.map((name) async {
        final data = await rootBundle.load('$rpgInventoryAssetPath/$name');
        final codec = await ui.instantiateImageCodec(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
        final image = (await codec.getNextFrame()).image;
        codec.dispose();
        return MapEntry(name, image);
      }),
    );
    final shaders = await Future.wait(
      [
        'liquid',
        'glass',
        'haze',
        'sheen',
        'seal',
        'meter',
        'bottle_aura',
        'magic_gradient',
      ].map(
        (name) async => MapEntry(
          name,
          await ui.FragmentProgram.fromAsset(
            '$rpgInventoryShaderPath/$name.frag',
          ),
        ),
      ),
    );
    final resources = RpgResources._(
      Map.fromEntries(entries),
      Map.fromEntries(shaders),
    );
    _current = resources;
    return resources;
  }
}

class RpgBottleShaders {
  RpgBottleShaders(RpgResources resources, RpgPotion potion)
    : body = resources.programs['liquid']!.fragmentShader(),
      lens = resources.programs['liquid']!.fragmentShader(),
      glass = resources.programs['glass']!.fragmentShader(),
      aura = resources.programs['bottle_aura']!.fragmentShader(),
      bubbles = List.generate(
        14,
        (_) => List.generate(
          3,
          (_) => RpgCachedGradient(resources.programs['magic_gradient']!),
        ),
      ) {
    final mask = resources.images['potions/${potion.kind}-mask.png']!;
    for (final shader in [body, lens, glass]) {
      shader.setImageSampler(0, mask);
    }
  }
  final ui.FragmentShader body, lens, glass, aura;
  final List<List<RpgCachedGradient>> bubbles;
  String? kind;
  void usePotion(RpgResources r, RpgPotion p) {
    if (kind == p.kind) return;
    kind = p.kind;
    final mask = r.images['potions/${p.kind}-mask.png']!;
    body.setImageSampler(0, mask);
    lens.setImageSampler(0, mask);
    glass.setImageSampler(0, mask);
  }

  void dispose() {
    body.dispose();
    lens.dispose();
    glass.dispose();
    aura.dispose();
    for (final row in bubbles) {
      for (final g in row) {
        g.dispose();
      }
    }
  }
}
