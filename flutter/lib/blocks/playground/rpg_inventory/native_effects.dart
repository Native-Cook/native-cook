import 'dart:math' as math;
import 'dart:typed_data';

import 'engine.dart';
import 'model.dart';
import 'native_physics.dart';

/// Fixed-capacity persistent view models. Bodies run at the original60Hz;
/// MagicCanvasView uses its original120Hz, separate from the wall-time story clock.
class RpgNativeEffects {
  RpgEngine? _engine;
  int _epoch = -1;
  final _selectedColor = Float32List(3);
  final _liquids = <String, _LiquidView>{};
  final _magic = <String, _MagicView>{};
  RpgLiquidState liquid(String key) => _liquids[key]!.state;
  RpgMagicState magic(String key) => _magic[key]!.state;
  RpgMagicOptions magicOptions(String key) => _magic[key]!.options!;
  int _seed(String key) {
    var h = 5489;
    for (final c in key.codeUnits) {
      h = ((h * 31) ^ c) & 0xffffffff;
    }
    return h;
  }

  bool _chapterAt(RpgEngine e, double t) {
    if (!e.touring) return !e.inventory;
    final x = (t - e.tourOrigin) % rpgInventoryLoop;
    return x < 7.4 || x >= 13.7;
  }

  bool _modalAt(RpgEngine e, double t) {
    if (!e.touring) return e.modal;
    final x = (t - e.tourOrigin) % rpgInventoryLoop;
    return x >= 2.7 && x < 7.14 || x >= 10.5 && x < 13.54;
  }

  int _selected(RpgEngine e, double t) {
    var id = e.modalSelections.isEmpty
        ? e.index
        : e.modalSelections.first.index;
    for (final row in e.modalSelections) {
      if (row.at > t) break;
      id = row.index;
    }
    return id;
  }

  void sync(RpgEngine e) {
    if (!identical(_engine, e) || _epoch != e.visualEpoch) {
      _engine = e;
      _epoch = e.visualEpoch;
      for (final view in _liquids.values) {
        view.generation = -1;
      }
      for (final view in _magic.values) {
        view.generation = -1;
      }
    }
    _selectedColor[0] = rpgPotions[e.index].tint.r;
    _selectedColor[1] = rpgPotions[e.index].tint.g;
    _selectedColor[2] = rpgPotions[e.index].tint.b;
    void body(String key, String scope, int generation, int id, double born) {
      final view = _liquids.putIfAbsent(key, () => _LiquidView(_seed(key)));
      if (view.generation != generation) {
        final glow = scope == 'slot'
            ? .45
            : scope == 'inventory'
            ? .7
            : scope == 'modal'
            ? (id == _selected(e, born) ? 1.0 : .5)
            : .9;
        final aura = scope == 'inventory'
            ? .85
            : scope == 'modal'
            ? (e.lifted == id ? 0.0 : glow)
            : 0.0;
        view.reset(generation, id, born, glow, aura);
      }
      final targetFrame = math.max(0, ((e.now - born) * 60 + 1e-6).floor());
      while (view.frame < targetFrame) {
        final at = born + (view.frame + 1) / 60;
        final p = rpgPotions[id], meta = rpgBottleMeta[p.kind]!;
        var active = false, glow = .45, aura = 0.0;
        if (scope == 'slot') {
          active = _chapterAt(e, at) && !_modalAt(e, at);
        }
        if (scope == 'inventory') {
          active = !_chapterAt(e, at) && !_modalAt(e, at);
          glow = .7;
          aura = e.modal && e.lifted == id ? 0 : .85;
        }
        if (scope == 'modal') {
          final selected = _selected(e, at);
          active = (id - selected).abs() <= 1;
          glow = id == selected ? 1 : .5;
          aura = glow;
        }
        if (scope.startsWith('flyer')) {
          active = true;
          glow = .9;
        }
        final state = view.state;
        state
          ..targetLevel = p.fill
          ..targetGlow = glow
          ..targetAura = aura
          ..metaLeft = meta.left
          ..metaRight = meta.right
          ..metaFull = meta.full
          ..metaEmpty = meta.empty
          ..animating = active && !e.reduced;
        while (view.command < e.liquidCommands.length) {
          final command = e.liquidCommands[view.command];
          if (command.at > at + 1e-7) break;
          view.command++;
          if (command.scope != scope ||
              command.generation !=
                  (scope.startsWith('flyer')
                      ? e.modalGeneration
                      : generation) ||
              command.item != id ||
              e.reduced)
            continue;
          if (command.velocity != null) state.velocity = command.velocity!;
          if (command.force != 0) state.slosh(command.force);
        }
        if (e.reduced) {
          state.settle();
        } else if (state.moving) {
          state.step(1 / 60);
          state.collide();
        }
        view.frame++;
      }
      final p = rpgPotions[id], m = rpgBottleMeta[p.kind]!;
      view.state
        ..metaLeft = m.left
        ..metaRight = m.right
        ..metaFull = m.full
        ..metaEmpty = m.empty;
      view.state.animating =
          !e.reduced &&
          (scope == 'slot'
              ? !e.inventory && !e.modal
              : scope == 'inventory'
              ? !e.modal
              : scope == 'modal'
              ? (id - e.index).abs() <= 1
              : true);
      // A reduced-motion action can happen without another ticker frame.
      if (e.reduced) {
        view.state
          ..targetLevel = rpgPotions[id].fill
          ..settle();
      }
    }

    if (e.equipped != null)
      body('slot', 'slot', e.slotGeneration, e.equipped!, e.visualResetAt);
    if (e.inventory) {
      for (var i = 0; i < 5; i++) {
        body(
          'inventory$i',
          'inventory',
          e.inventoryGeneration,
          i,
          e.inventoryAt,
        );
      }
    }
    if (e.modal) {
      for (var i = 0; i < 5; i++) {
        body('modal$i', 'modal', e.modalGeneration, i, e.openAt);
      }
    }
    if (e.flight != null)
      body(
        'flyer',
        e.closing ? 'flyerClose' : 'flyerOpen',
        e.modalGeneration * 2 + (e.closing ? 1 : 0),
        e.flight!,
        e.closing ? e.closeAt : e.openAt,
      );
    _field(
      e,
      'chapterAir',
      e.visualResetAt,
      0,
      0,
      .32,
      const [.4980392157, .7843137255, 1],
      .5,
      .3,
      180,
      1,
      0,
    );
    _field(
      e,
      'chapterHeader',
      e.visualResetAt,
      0,
      .3,
      0,
      const [.3607843137, .7215686275, 1],
      .5,
      (e.layout.top + 16) / (e.layout.top + 71),
      110,
      .5,
      0,
      height: e.layout.top + 71,
    );
    if (e.inventory) {
      _field(
        e,
        'inventoryAir',
        e.inventoryAt,
        e.inventoryGeneration,
        0,
        .3,
        const [.5607843137, .8470588235, 1],
        .5,
        .3,
        180,
        1,
        1,
      );
      _field(
        e,
        'inventoryHeader',
        e.inventoryAt,
        e.inventoryGeneration,
        .3,
        0,
        const [.4235294118, .7686274510, 1],
        .5,
        (e.layout.top + 26) / (e.layout.top + 90),
        96,
        .5,
        1,
        height: e.layout.top + 90,
      );
    }
    if (e.modal) {
      _field(
        e,
        'modal',
        e.openAt,
        e.modalGeneration,
        1,
        .45,
        _selectedColor,
        .5,
        (e.layout.modalTop + 4) / e.layout.h,
        170,
        1,
        2,
      );
    }
    _field(
      e,
      'strike',
      e.visualResetAt,
      0,
      0,
      0,
      const [.5607843137, .8470588235, 1],
      .5,
      .3,
      180,
      1,
      3,
    );
    _field(
      e,
      'arrival',
      e.visualResetAt,
      0,
      0,
      0,
      const [.2862745098, .7686274510, 1],
      .5,
      .3,
      180,
      1,
      3,
    );
    if (e.modal)
      _field(
        e,
        'flash',
        e.openAt,
        e.modalGeneration,
        0,
        0,
        _selectedColor,
        .5,
        .3,
        180,
        1,
        3,
      );
  }

  void _field(
    RpgEngine e,
    String key,
    double born,
    int generation,
    double intensity,
    double dust,
    List<double> color,
    double ox,
    double oy,
    double reach,
    double sparkle,
    int scope, {
    double? height,
  }) {
    final view = _magic.putIfAbsent(key, () => _MagicView(_seed(key), color));
    if (view.generation != generation) view.reset(generation, born, color);
    view.setPropColor(color);
    view.setOptions(
      e.layout.w,
      height ?? e.layout.h,
      ox,
      oy,
      reach,
      intensity,
      dust,
      sparkle,
      view.target[0],
      view.target[1],
      view.target[2],
      e.reduced,
    );
    final targetFrame = math.max(0, ((e.now - born) * 120 + 1e-6).floor());
    while (view.frame < targetFrame) {
      final at = born + (view.frame + 1) / 120;
      final active = scope == 0
          ? _chapterAt(e, at) && !_modalAt(e, at)
          : scope == 1
          ? !_chapterAt(e, at) && !_modalAt(e, at)
          : scope == 2
          ? (!e.closing || at < e.closeAt)
          : true;
      final i = active ? intensity : 0.0, d = active ? dust : 0.0;
      var red = view.target[0], green = view.target[1], blue = view.target[2];
      while (view.command < e.magicCommands.length) {
        final command = e.magicCommands[view.command];
        if (command.at > at + 1e-7) break;
        view.command++;
        if (command.field != key || e.reduced) continue;
        red = view.target[0] = command.color[0];
        green = view.target[1] = command.color[1];
        blue = view.target[2] = command.color[2];
        view.state.burst(RpgMagicBurst(command.x, command.y, command.power));
      }
      view.setOptions(
        e.layout.w,
        height ?? e.layout.h,
        ox,
        oy,
        reach,
        i,
        d,
        sparkle,
        red,
        green,
        blue,
        e.reduced,
      );
      if (!e.reduced) view.state.step(view.options!, 1 / 120);
      view.frame++;
    }
    if (e.reduced) {
      view.state.quiet();
      view.state.intensity = scope == 0
          ? (e.inventory || e.modal ? 0 : intensity)
          : scope == 1
          ? (!e.inventory || e.modal ? 0 : intensity)
          : intensity;
    }
  }
}

class _LiquidView {
  _LiquidView(this.seed) : state = RpgLiquidState(seed: seed);
  final int seed;
  final RpgLiquidState state;
  int generation = -1, frame = 0, command = 0;
  void reset(int gen, int id, double born, double glow, double aura) {
    generation = gen;
    frame = command = 0;
    final p = rpgPotions[id];
    state.reset(seed, p.fill, glow, aura);
  }
}

class _MagicView {
  _MagicView(this.seed, List<double> color)
    : state = RpgMagicState(seed: seed, color: color);
  final int seed;
  final RpgMagicState state;
  int generation = -1, frame = 0, command = 0;
  RpgMagicOptions? options;
  final target = Float32List(3), _prop = List<double>.filled(3, 0);
  void setPropColor(List<double> color) {
    if (_prop[0] == color[0] && _prop[1] == color[1] && _prop[2] == color[2])
      return;
    for (var i = 0; i < 3; i++) {
      _prop[i] = target[i] = color[i];
    }
  }

  void reset(int gen, double born, List<double> color) {
    generation = gen;
    frame = command = 0;
    options = null;
    state.reset(seed, color);
    for (var i = 0; i < 3; i++) {
      _prop[i] = target[i] = color[i];
    }
  }

  void setOptions(
    double w,
    double h,
    double ox,
    double oy,
    double reach,
    double i,
    double dust,
    double sparkle,
    double r,
    double g,
    double b,
    bool calm,
  ) {
    final o = options;
    if (o != null &&
        o.width == w &&
        o.height == h &&
        o.originX == ox &&
        o.originY == oy &&
        o.reach == reach &&
        o.intensity == i &&
        o.dust == dust &&
        o.sparkle == sparkle &&
        o.color[0] == r &&
        o.color[1] == g &&
        o.color[2] == b &&
        o.calm == calm)
      return;
    options = RpgMagicOptions(
      width: w,
      height: h,
      originX: ox,
      originY: oy,
      reach: reach,
      intensity: i,
      dust: dust,
      sparkle: sparkle,
      color: [r, g, b],
      calm: calm,
    );
  }
}
