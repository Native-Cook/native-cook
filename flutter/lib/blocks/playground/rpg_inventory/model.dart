import 'dart:math' as math;
import 'dart:ui';

const rpgInventoryLoop = 16.0;
const rpgInventoryAssetPath = 'lib/blocks/playground/rpg_inventory/assets';
const rpgInventoryShaderPath = 'lib/blocks/playground/rpg_inventory/shaders';

class RpgPotion {
  const RpgPotion(
    this.id,
    this.name,
    this.kind,
    this.tint,
    this.base,
    this.qty,
    this.effect,
    this.desc,
    this.attack,
    this.defense,
    this.magic,
  );
  final String id, name, kind, effect, desc;
  final Color tint, base;
  final int qty, attack, defense, magic;
  double get fill => .22 + .78 * qty / 6;
}

const rpgPotions = <RpgPotion>[
  RpgPotion(
    'life',
    'Life Potion',
    'round',
    Color(0xFFFF4062),
    Color(0xFFB3102E),
    3,
    'Restores 50 HP',
    'Sweet and quick.\nCloses fresh wounds.',
    1,
    3,
    5,
  ),
  RpgPotion(
    'mana',
    'Mana Elixir',
    'hex',
    Color(0xFF6BFF8E),
    Color(0xFF0EA845),
    4,
    'Restores 40 MP',
    'Moss and moonwater.\nClears the mind.',
    1,
    1,
    6,
  ),
  RpgPotion(
    'clarity',
    'Elixir of Clarity',
    'cone',
    Color(0xFF5CC0FF),
    Color(0xFF6B3DFF),
    4,
    'Boosts magic by +5 for 1 round',
    'Sharpens focus until the next turn.',
    2,
    1,
    5,
  ),
  RpgPotion(
    'phoenix',
    'Phoenix Draught',
    'drop',
    Color(0xFFFFD45C),
    Color(0xFFFF5A1F),
    3,
    'Revives with 30 HP',
    'Ember-bright and fierce.\nRise once more.',
    4,
    2,
    2,
  ),
  RpgPotion(
    'heart',
    'Heartbloom Tonic',
    'onion',
    Color(0xFFFF6FE0),
    Color(0xFFA21EFF),
    3,
    'Restores 80 HP over time',
    'Petals steeped at dusk.\nMends deeply.',
    1,
    4,
    3,
  ),
];

class RpgChoice {
  const RpgChoice(this.text, this.stats, this.xp);
  final String text;
  final List<String> stats;
  final double xp;
}

const rpgChoices = [
  RpgChoice('Break the seal using a spell', ['58/100', '320', '-3', '-1'], .9),
  RpgChoice('Read the runes carefully first', [
    '72/100',
    '300',
    '-1',
    '+4',
  ], .76),
  RpgChoice('Leave and return with help', ['72/100', '320', '-1', '+2'], .62),
];

class RpgBottleMeta {
  const RpgBottleMeta(this.left, this.right, this.top, this.full);
  final double left, right, top, full;
  double get empty => .9087;
}

const rpgBottleMeta = {
  'round': RpgBottleMeta(.1629, .8371, .4315, .5409),
  'hex': RpgBottleMeta(.1988, .8012, .4106, .5409),
  'cone': RpgBottleMeta(.1765, .8235, .3802, .5584),
  'drop': RpgBottleMeta(.3055, .6945, .3698, .4650),
  'onion': RpgBottleMeta(.2471, .7529, .3851, .5292),
};
Rect rpgRect(double x, double y, double w, double h) =>
    Rect.fromLTWH(x, y, w, h);
Rect rpgBottleRect(double x, double y, double width, double h) => rpgRect(
  x + (width - (h * 640 / 768).roundToDouble()) / 2,
  y,
  (h * 640 / 768).roundToDouble(),
  h,
);

/// All hit regions, shader bounds and flying bottles use these same source rects.
class RpgLayout {
  RpgLayout(this.w, this.h, this.top, this.bottom);
  final double w, h, top, bottom;
  Rect get chapterCard => rpgRect(14, top + 184, w - 28, 199);
  double get choicesTop => chapterCard.bottom + 31;
  Rect choice(int i) => rpgRect(28, choicesTop + i * 71, w - 56, 56);
  Rect slot(int i) => rpgRect(w / 2 - 118.5 + i * 83, choicesTop + 222, 71, 71);
  Rect get slotBottle =>
      rpgBottleRect(slot(1).left, slot(1).top + 35.5 - 80 * .61, 71, 80);
  double get inventoryWidth => (w - 65) / 2;
  double get inventoryHeight => (inventoryWidth * 1.16).roundToDouble();
  Rect inventoryCard(int i) => rpgRect(
    26 + i % 2 * (inventoryWidth + 13),
    top + 106 + i ~/ 2 * (inventoryHeight + 18),
    inventoryWidth,
    inventoryHeight,
  );
  Rect inventoryBottle(int i) {
    final c = inventoryCard(i);
    return rpgBottleRect(c.left, c.top, c.width, c.height - 44);
  }

  double get modalWidth => math.min(228, w - 128);
  double get modalTop => math.max(top + 96, (h - 510) / 2 + 22);
  Rect get modalPanel => rpgRect(14, modalTop, w - 28, 510);
  Rect get modalCard => rpgRect(34, modalTop + 46, modalWidth, 372);
  Rect get modalBottle => rpgBottleRect(
    34,
    modalCard.top + (84 - 187 * .56).roundToDouble(),
    modalWidth,
    187,
  );
  Rect get carousel =>
      Rect.fromLTRB(16, modalCard.top - 6, w - 16, modalCard.bottom + 50);
  double get modalStride => modalWidth + 16;
}
