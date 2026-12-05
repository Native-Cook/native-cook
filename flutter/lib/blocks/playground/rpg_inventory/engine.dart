import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';

import '../../../shared/paint_kit.dart' show smoothstep, spring;
import 'model.dart';
import 'native_physics.dart';

class RpgTarget {
  const RpgTarget(this.label, this.rect, [this.action]);
  final String label;
  final Rect rect;
  final VoidCallback? action;
}

/// Closed form of the original meter's mass-one spring (k=70, damping=15.5).
class _RpgMeterTransition {
  const _RpgMeterTransition(this.at, this.from, this.to, this.velocity);
  final double at, from, to, velocity;
  double value(double time) => spring(
    from,
    to,
    math.max(0, time - at),
    velocity: velocity,
    stiffness: 70,
    damping: 15.5 / (2 * math.sqrt(70)),
  );
  double speed(double time) {
    final t = math.max(0.0, time - at), x = from - to;
    const decay = 15.5 / 2;
    final frequency = math.sqrt(70 - decay * decay);
    final b = (velocity + decay * x) / frequency;
    return math.exp(-decay * t) *
        ((-decay * x + b * frequency) * math.cos(frequency * t) +
            (-decay * b - x * frequency) * math.sin(frequency * t));
  }
}

/// The verified Kotlin controller, including state recovery after skipped frames.
class RpgEngine extends ChangeNotifier {
  RpgEngine({this.onLand});
  final VoidCallback? onLand;
  final controls = ValueNotifier<int>(0);
  int visualEpoch = 0,
      inventoryGeneration = 0,
      modalGeneration = 0,
      slotGeneration = 0;
  double visualResetAt = 0, inventoryAt = 0;
  bool touring = false;
  double get tourOrigin => _demoOrigin;
  final liquidCommands = <RpgLiquidCommand>[];
  final magicCommands = <RpgMagicCommand>[];
  final modalSelections = <RpgTimedIndex>[];
  void _liquid(
    String scope,
    int item,
    double at,
    double force, {
    int? generation,
    double? velocity,
  }) {
    final command = RpgLiquidCommand(
      scope,
      generation ??
          (scope == 'modal'
              ? modalGeneration
              : scope == 'inventory'
              ? inventoryGeneration
              : slotGeneration),
      item,
      at,
      force: force,
      velocity: velocity,
    );
    var i = liquidCommands.length;
    while (i > 0 && liquidCommands[i - 1].at > at) {
      i--;
    }
    liquidCommands.insert(i, command);
  }

  void _magic(
    String field,
    double at,
    double x,
    double y,
    double power,
    Color color,
  ) {
    final command = RpgMagicCommand(field, at, x, y, power, [
      color.r,
      color.g,
      color.b,
    ]);
    var i = magicCommands.length;
    while (i > 0 && magicCommands[i - 1].at > at) {
      i--;
    }
    magicCommands.insert(i, command);
  }

  void openInventory() {
    if (inventory) return;
    inventory = true;
    inventoryGeneration++;
    inventoryAt = now;
    tab = 0;
    final ids = order;
    for (var i = 0; i < 5; i++) {
      _liquid('inventory', ids[i], now + .42 + i * .055, i.isOdd ? -1.8 : 1.8);
    }
  }

  void closeInventory() {
    inventory = false;
    tab = 2;
  }

  void setLiquidVelocity(double value) {
    for (var i = 0; i < 5; i++) {
      _liquid('modal', i, now, 0, velocity: value);
    }
  }

  RpgLayout layout = RpgLayout(402, 874, 44, 34);
  double now = 0, choiceAt = -10, carouselAt = -10, openAt = 0, closeAt = 0;
  double sortAt = -10, arrivalAt = -10, slosh = 0, sloshAt = -10, drag = 0;
  bool inventory = false, sorted = false, modal = false, closing = false;
  bool reduced = false, held = false;
  int? equipped = 0, pending, flight, lifted;
  int choice = 2, oldChoice = 2, tab = 2, index = 0, oldIndex = 0;
  Rect? flightFrom, flightTo;
  List<int> oldOrder = [0, 1, 2, 3, 4];
  bool? _queuedClose;
  double _queueAt = 0, _lastTouch = -10, _demoOrigin = 0;
  int _lastBeat = -1;
  bool _manual = false, _silent = false;
  _RpgMeterTransition _meter = const _RpgMeterTransition(-10, .62, .62, 0);
  _RpgMeterTransition? _meterGain;

  double get meterValue =>
      reduced ? _meter.to : _meter.value(now).clamp(0.0, 1.0);
  double get meterSpeed => reduced ? 0 : _meter.speed(now);
  double get meterGainAge =>
      _meterGain == null ? double.infinity : now - _meterGain!.at;
  double meterGainValueAt(double age) => _meterGain == null
      ? meterValue
      : _meterGain!.value(_meterGain!.at + age).clamp(0.0, 1.0);
  double get meterFlash =>
      reduced || meterGainAge < 0 ? 0 : math.exp(-2.2 * meterGainAge);
  double get meterGlint {
    if (reduced) return -1;
    final elapsed = _meterGain == null ? artTime(now) - 1.2 : meterGainAge;
    if (elapsed < 0) return -1;
    final phase =
        elapsed %
        4.65; // 1.25 s sweep, followed by the source's 3.4 s quiet period.
    return phase <= 1.25 ? phase / 1.25 : -1;
  }

  void _setMeter(double target, {bool instant = false, bool pulse = true}) {
    final previousTarget = _meter.to, value = meterValue, velocity = meterSpeed;
    _meter = _RpgMeterTransition(
      now,
      instant || reduced ? target : value,
      target,
      instant || reduced ? 0 : velocity,
    );
    if (pulse && target > previousTarget && !reduced) _meterGain = _meter;
  }

  /// OS accessibility changes settle motion without discarding the user's choices.
  void setReduced(bool value) {
    if (reduced == value) return;
    reduced = value;
    if (value) {
      liquidCommands.removeWhere((event) => event.at > now);
      magicCommands.removeWhere((event) => event.at > now);
      final queued = _queuedClose;
      if (queued != null) {
        _queuedClose = null;
        close(queued);
      } else if (closing) {
        _clearModal();
      } else {
        flight = null;
      }
      oldIndex = index;
      carouselAt = -10;
      oldOrder = order;
      sortAt = -10;
      slosh = drag = 0;
      oldChoice = choice;
      choiceAt = -10;
      _setMeter(rpgChoices[choice].xp, instant: true, pulse: false);
      _meterGain = null;
    }
    changed();
  }

  List<int> get order {
    final ids = [0, 1, 2, 3, 4];
    if (sorted) {
      ids.sort((a, b) {
        final n = rpgPotions[b].qty.compareTo(rpgPotions[a].qty);
        return n == 0 ? rpgPotions[a].name.compareTo(rpgPotions[b].name) : n;
      });
    }
    return ids;
  }

  double artTime(double t) =>
      reduced ? 0 : (t - _demoOrigin) % rpgInventoryLoop;
  double get wobble => reduced
      ? 0
      : slosh * math.exp(-(now - sloshAt) * 3) * math.cos((now - sloshAt) * 11);
  void _land() {
    if (!_silent) onLand?.call();
  }

  void changed({bool semantics = true}) {
    if (_silent) return;
    if (semantics) controls.value++;
    notifyListeners();
  }

  void touch() {
    _lastTouch = now;
    _manual = true;
  }

  void act(VoidCallback action) {
    touch();
    action();
    changed();
  }

  void pick(int i) {
    if (i == choice) return;
    _setMeter(rpgChoices[i].xp);
    oldChoice = choice;
    choice = i;
    choiceAt = now;
    final r = layout.choice(i);
    _magic(
      'strike',
      now + .2,
      r.right - 30,
      r.center.dy,
      .24,
      const Color(0xFF8FD8FF),
    );
    _land();
  }

  void sort() {
    oldOrder = order;
    sorted = !sorted;
    final next = order;
    for (var i = 0; i < 5; i++) {
      final id = next[i],
          a = layout.inventoryCard(oldOrder.indexOf(next[i])),
          b = layout.inventoryCard(i);
      final dx = b.left - a.left + (b.top - a.top) * .3;
      if (dx.abs() > 1)
        _liquid('inventory', id, now, (dx / 45).clamp(-4.0, 4.0));
    }
    sortAt = now;
    sloshAt = now;
    slosh = 3;
    _land();
  }

  void goTo(int i) {
    if (i == index) return;
    oldIndex = index;
    index = i;
    carouselAt = now;
    modalSelections.add(RpgTimedIndex(now, i));
    sloshAt = now;
    slosh = i > oldIndex ? -2.6 : 2.6;
    _land();
  }

  Rect? _origin(int i) => inventory
      ? layout.inventoryBottle(order.indexOf(i))
      : equipped == i
      ? layout.slotBottle
      : null;
  void open(int? i) {
    modal = true;
    lifted = i;
    closing = false;
    index = i ?? 0;
    oldIndex = index;
    pending = equipped;
    openAt = now;
    modalGeneration++;
    modalSelections.clear();
    modalSelections.add(RpgTimedIndex(now, index));
    _liquid('flyerOpen', index, now, -2.6, generation: modalGeneration);
    _liquid('modal', index, now + .76, 1.8);
    flight = reduced || i == null || _origin(i) == null ? null : i;
    flightFrom = flight == null ? null : _origin(flight!);
    flightTo = layout.modalBottle;
    slosh = -2.6;
    sloshAt = now;
  }

  void toggle() {
    pending = pending == index ? null : index;
    slosh = pending == index ? 2.2 : -2.2;
    sloshAt = now;
    _liquid('modal', index, now, slosh);
    if (pending == index) {
      final b = layout.modalBottle;
      _magic(
        'flash',
        now,
        b.center.dx,
        b.top + b.height * .55,
        .55,
        rpgPotions[index].tint,
      );
    }
    _land();
  }

  void close(bool commit) {
    if (!modal || closing || _queuedClose != null) return;
    final target = inventory
        ? index
        : commit
        ? pending
        : equipped;
    if (target != null && target != index && !reduced) {
      goTo(target);
      _queuedClose = commit;
      _queueAt = now;
      return;
    }
    if (commit) {
      if (pending == null && equipped != null) slotGeneration++;
      equipped = pending;
      _land();
    }
    if (reduced) {
      _clearModal();
      return;
    }
    closing = true;
    closeAt = now;
    flight = target;
    lifted = target;
    if (target != null)
      _liquid('flyerClose', target, now, 2.4, generation: modalGeneration);
    flightFrom = layout.modalBottle;
    flightTo = target == null
        ? null
        : inventory
        ? layout.inventoryBottle(order.indexOf(target))
        : layout.slotBottle;
    slosh = 2.4;
    sloshAt = now;
  }

  void _clearModal() {
    modal = false;
    closing = false;
    flight = null;
    lifted = null;
    _queuedClose = null;
  }

  void reset() {
    visualEpoch++;
    visualResetAt = now;
    liquidCommands.clear();
    magicCommands.clear();
    modalSelections.clear();
    inventoryGeneration = modalGeneration = slotGeneration = 0;
    inventoryAt = now;
    inventory = false;
    sorted = false;
    equipped = 0;
    choice = oldChoice = 2;
    tab = 2;
    _clearModal();
    drag = 0;
    choiceAt = sortAt = arrivalAt = -10;
    _meter = const _RpgMeterTransition(-10, .62, .62, 0);
    _meterGain = null;
  }

  void tick(double t, bool autoPlay) {
    now = t;
    var dirty = false;
    final queued = _queuedClose;
    if (queued != null && now - _queueAt > .38) {
      _queuedClose = null;
      close(queued);
      dirty = true;
    }
    if (modal && !closing && flight != null && now - openAt > .76) {
      flight = null;
      arrivalAt = now;
      _land();
      dirty = true;
    }
    if (modal && closing && now - closeAt > (reduced ? .12 : .74)) {
      final landed = flight, dest = flightTo;
      if (landed != null && dest != null) {
        _liquid(
          inventory ? 'inventory' : 'slot',
          landed,
          now,
          inventory ? 2.6 : 2.8,
        );
        _magic(
          'arrival',
          now,
          dest.center.dx,
          dest.top + dest.height * .6,
          inventory ? .5 : .6,
          rpgPotions[landed].tint,
        );
      }
      _clearModal();
      arrivalAt = sloshAt = now;
      slosh = 2.8;
      _land();
      dirty = true;
    }
    touring = autoPlay && !_manual && !reduced;
    if (autoPlay && !reduced) {
      if (_manual && (held || now - _lastTouch < 2)) {
        changed(semantics: dirty);
        return;
      }
      if (_manual) {
        reset();
        _demoOrigin = now;
        _lastBeat = -1;
        _manual = false;
        dirty = true;
      }
      final loopTime = (now - _demoOrigin) % rpgInventoryLoop;
      final beat = loopTime < 1.5
          ? 0
          : loopTime < 2.7
          ? 1
          : loopTime < 3.5
          ? 2
          : loopTime < 5.3
          ? 3
          : loopTime < 6.4
          ? 4
          : loopTime < 7.4
          ? 5
          : loopTime < 9
          ? 6
          : loopTime < 10.5
          ? 7
          : loopTime < 11.6
          ? 8
          : loopTime < 12.8
          ? 9
          : loopTime < 13.7
          ? 10
          : loopTime < 14.7
          ? 11
          : 12;
      if (beat != _lastBeat) {
        _lastBeat = beat;
        dirty = true;
        if (beat >= 2 && beat <= 11) {
          if (choice != 0) _setMeter(.9, instant: true, pulse: false);
          choice = oldChoice = 0;
        }
        switch (beat) {
          case 0:
            reset();
          case 1:
            inventory = modal = false;
            equipped = 0;
            sorted = false;
            pick(0);
          case 2:
            inventory = false;
            equipped = 0;
            open(0);
          case 3:
            inventory = false;
            equipped = 0;
            if (!modal) open(0);
            goTo(2);
          case 4:
            inventory = false;
            equipped = 0;
            if (!modal) open(2);
            goTo(2);
            if (pending != 2) toggle();
          case 5:
            inventory = false;
            if (!modal) open(2);
            index = oldIndex = 2;
            pending = 2;
            close(true);
          case 6:
            _clearModal();
            openInventory();
            sorted = false;
            equipped = 2;
            tab = 0;
          case 7:
            _clearModal();
            openInventory();
            equipped = 2;
            sorted = false;
            sort();
          case 8:
            openInventory();
            equipped = 2;
            sorted = true;
            open(2);
          case 9:
            openInventory();
            equipped = 2;
            sorted = true;
            if (!modal) open(2);
            goTo(3);
            pending = 2;
          case 10:
            openInventory();
            equipped = 2;
            sorted = true;
            if (!modal) open(3);
            index = oldIndex = 3;
            pending = 2;
            close(false);
          case 11:
            _clearModal();
            inventory = false;
            tab = 2;
            equipped = 2;
          case 12:
            _clearModal();
            inventory = false;
            tab = 2;
            equipped = 0;
            sorted = false;
            pick(2);
            slosh = 0;
        }
      }
    }
    changed(semantics: dirty);
  }

  static RpgEngine atTime(double t, {RpgLayout? layout}) {
    final e = RpgEngine().._silent = true;
    if (layout != null) e.layout = layout;
    final target = t % rpgInventoryLoop;
    e.tick(0, true);
    for (var n = 1; n <= (target * 60).floor(); n++) {
      e.tick(n / 60, true);
    }
    e.tick(target, true);
    e._silent = false;
    return e;
  }

  double modalOpacity(double t) => reduced
      ? 1
      : closing
      ? 1 - smoothstep((t - closeAt) / .46)
      : smoothstep((t - openAt) / .46);
  Rect? get flightRect {
    final a = flightFrom, b = flightTo;
    if (a == null || b == null) return null;
    final u = reduced
        ? 1.0
        : ((now - (closing ? closeAt : openAt)) / .74).clamp(0.0, 1.0);
    return Rect.lerp(
      a,
      b,
      1 - math.pow(1 - u, 3).toDouble(),
    )!.shift(Offset(0, -math.sin(u * math.pi) * 64));
  }

  List<RpgTarget> get readouts {
    final l = layout;
    if (modal) {
      final p = rpgPotions[index], r = l.modalCard;
      return [
        RpgTarget('Potions', rpgRect(14, l.modalTop, l.w - 28, 28)),
        RpgTarget(
          '${p.name}. ${p.desc.replaceAll('\n', ' ')}',
          rpgRect(r.left + 12, r.top + 166, r.width - 24, 58),
        ),
        RpgTarget(
          'Attack +${p.attack}, Defense +${p.defense}, Magic +${p.magic}',
          rpgRect(r.left + 12, r.top + 233, r.width - 26, 76),
        ),
      ];
    }
    if (inventory)
      return [RpgTarget('INVENTORY', rpgRect(70, l.top + 8, l.w - 140, 44))];
    final stats = rpgChoices[choice].stats;
    return [
      RpgTarget('Level 4', rpgRect(70, l.top - 6, l.w - 140, 44)),
      RpgTarget(
        'Experience ${(rpgChoices[choice].xp * 100).round()} percent',
        rpgRect(16, l.top + 73, l.w - 32, 24),
      ),
      RpgTarget(
        'Health ${stats[0]}, Coins ${stats[1]}, Rage ${stats[2]}, Mana ${stats[3]}',
        rpgRect(16, l.top + 122, l.w - 32, 32),
      ),
      RpgTarget(
        'CHAPTER 3. The magical seal hums beneath your hand. It could be broken — but at a cost.',
        l.chapterCard,
      ),
    ];
  }

  List<RpgTarget> get targets {
    final l = layout, result = <RpgTarget>[];
    void add(String label, Rect r, VoidCallback action) =>
        result.add(RpgTarget(label, r, () => act(action)));
    if (modal) {
      if (closing || _queuedClose != null) return result;
      add(
        'Dismiss potions',
        rpgRect(0, 0, l.w, l.modalTop),
        () => close(false),
      );
      add(
        'Close potions',
        rpgRect(l.w - 54, l.top + 2, 44, 44),
        () => close(false),
      );
      add(
        'Dismiss potions',
        rpgRect(
          0,
          l.modalPanel.bottom,
          l.w,
          math.max(0, l.h - l.modalPanel.bottom),
        ),
        () => close(false),
      );
      for (var i = 0; i < 5; i++) {
        final item = i, x = l.modalCard.left + (i - index) * l.modalStride;
        if (x >= l.w - 14 || x + l.modalWidth <= 14) continue;
        final r = rpgRect(
          math.max(16, x),
          l.modalCard.top,
          math.min(l.w - 16, x + l.modalWidth) - math.max(16, x),
          372,
        );
        if (i != index) {
          add('Show ${rpgPotions[i].name}', r, () => goTo(item));
        } else {
          add(
            pending == i ? 'UnEquip Item' : 'Equip Item',
            rpgRect(x + 12, l.modalCard.bottom - 52, l.modalWidth - 24, 40),
            toggle,
          );
        }
      }
      final by = l.modalCard.bottom + 20,
          available = l.w - 60,
          cancel = (available - 12) / 2.45;
      add('Cancel', rpgRect(30, by, cancel, 52), () => close(false));
      add(
        'Save Changes',
        rpgRect(42 + cancel, by, available - cancel - 12, 52),
        () => close(true),
      );
    } else if (inventory) {
      add('Back to chapter', rpgRect(8, l.top + 8, 44, 44), closeInventory);
      add(
        sorted ? 'Restore original order' : 'Sort potions by quantity',
        rpgRect(l.w - 52, l.top + 8, 44, 44),
        sort,
      );
      final sortedIds = order;
      for (var i = 0; i < 5; i++) {
        final item = sortedIds[i];
        add(
          '${rpgPotions[item].name}, ${rpgPotions[item].qty} owned',
          l.inventoryCard(i),
          () => open(item),
        );
      }
    } else {
      add('Open inventory', rpgRect(l.w - 52, l.top - 6, 44, 44), () {
        inventory = true;
        tab = 0;
      });
      for (var i = 0; i < 3; i++) {
        final item = i;
        add(rpgChoices[i].text, l.choice(i), () => pick(item));
      }
      add('Choose equipped potion', l.slot(1), () => open(equipped));
      const names = ['You', 'Talents', 'History', 'Voyage', 'Diary'];
      for (var i = 0; i < 5; i++) {
        final item = i;
        add(
          names[i],
          rpgRect(
            8 + i * (l.w - 16) / 5,
            l.h - l.bottom - 42,
            (l.w - 16) / 5,
            l.bottom + 42,
          ),
          () {
            tab = item;
            if (item == 0) openInventory();
            _land();
          },
        );
      }
    }
    return result;
  }

  @override
  void dispose() {
    controls.dispose();
    super.dispose();
  }
}
