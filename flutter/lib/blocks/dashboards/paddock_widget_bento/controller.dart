import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

typedef _M = PwbMotion;

/// A spring or quiet-fade move of the three cards (Swift `PositionTransition`). Positions are per
/// card id; NaN marks a card the transition leaves alone.
class _Transition {
  _Transition({
    required this.from,
    required this.to,
    required this.velocity,
    required this.startedAt,
    required this.duration,
    required this.stiffness,
    required this.damping,
    required this.mass,
    required this.quietFade,
    required this.selected,
    required this.scaleFrom,
    required this.shadowFrom,
    required this.rotationFrom,
  });

  final Float64List from, to, velocity;
  double startedAt;
  final double duration, stiffness, damping, mass;
  final bool quietFade;
  final int selected;
  final double scaleFrom, shadowFrom, rotationFrom;

  /// Writes positions, velocities and opacities at [now] (any of them may be null).
  void sample(
    double now,
    Float64List? positions,
    Float64List? velocities,
    Float64List? opacity,
  ) {
    final elapsed = math.max(0.0, now - startedAt);
    for (var id = 0; id < 3; id++) {
      final f = from[id], g = to[id];
      final start = !f.isNaN ? f : (!g.isNaN ? g : _M.slotY[0]);
      final target = !g.isNaN ? g : start;
      final delta = target - start;
      final moves = delta.abs() > .001;
      double p, v, o;
      if (elapsed >= duration) {
        p = target;
        v = 0;
        o = 1;
      } else if (quietFade) {
        final k = _M.clamp(elapsed / duration);
        p = start + delta * _M.smooth(k);
        v = duration > 0 ? delta * 6 * k * (1 - k) / duration : 0;
        o = moves ? (k < .5 ? 1 - k * 2 : (k - .5) * 2) : 1;
      } else {
        final vel = velocity[id].isNaN ? 0.0 : velocity[id];
        final omega = math.sqrt(stiffness / mass);
        final z = damping / (2 * math.sqrt(stiffness * mass));
        final x0 = start - target;
        if (z < 1) {
          final wd = omega * math.sqrt(1 - z * z);
          final c = (vel + z * omega * x0) / wd;
          final e = math.exp(-z * omega * elapsed);
          final cs = math.cos(wd * elapsed), sn = math.sin(wd * elapsed);
          p = target + e * (x0 * cs + c * sn);
          v = e * (-z * omega * (x0 * cs + c * sn) + wd * (-x0 * sn + c * cs));
        } else {
          final c = vel + omega * x0;
          final e = math.exp(-omega * elapsed);
          p = target + e * (x0 + c * elapsed);
          v = e * (c - omega * (x0 + c * elapsed));
        }
        o = 1;
      }
      positions?[id] = p;
      velocities?[id] = v;
      opacity?[id] = o;
    }
  }
}

/// The arrangement, press/drag, settling and demo controller (Swift `PaddockWidgetBentoController`),
/// on the block's clock in seconds. Demo order is ephemeral; the order changes only on a completed move.
class PwbController {
  List<int> order = [0, 1, 2];
  bool isActive = false,
      isVisible = false,
      isQuiet = false,
      autoPlay = false,
      isEditing = false;
  int dragged = -1;
  double? dragY;
  int? candidateIndex;

  double _anchor = 0;
  double? _frozenAt;
  int _pressID = -1;
  int? _pressOwner;
  double? _pressStartedAt;
  PwbFrame? _pressFrame;
  int? _dragOwner;
  double _pointerOffset = 0;
  List<int>? _dragOrigin, _dragVisual;
  Float64List? _dragSlots;
  double? restartAt;
  _Transition? _transition;

  bool get isDragging => dragged >= 0;
  bool get hasPendingPress => _pressID >= 0 && !isDragging;
  bool get hasTransition => _transition != null;

  /// Whether the demo loop is the thing on screen (the clock must run for it).
  bool get demoRuns =>
      isActive &&
      isVisible &&
      !isQuiet &&
      autoPlay &&
      _frozenAt == null &&
      !isEditing;

  void appear({
    required bool autoPlay,
    required bool quiet,
    required double now,
  }) {
    this.autoPlay = autoPlay;
    isQuiet = quiet;
    isActive = true;
    isVisible = true;
    isEditing = false;
    _clearGesture();
    _transition = null;
    restartAt = null;
    _frozenAt = null;
    _anchor = now;
  }

  void setVisible(bool visible, double now) {
    if (visible == isVisible) return;
    if (!visible) {
      _cancelImmediately();
      _freeze(now);
      isVisible = false;
    } else {
      isVisible = true;
      _unfreezeIfEligible(now);
    }
  }

  void setQuiet(bool quiet, double now) {
    if (quiet == isQuiet) return;
    if (quiet) {
      if (isDragging) {
        _retargetDrag(now, true);
      } else {
        _cancelImmediately();
      }
      _freeze(now);
      isQuiet = true;
    } else {
      isQuiet = false;
      if (isDragging) {
        _unfreezeIfEligible(now, shift: false);
        _retargetDrag(now, false);
      } else {
        _unfreezeIfEligible(now);
      }
    }
  }

  void setAutoPlay(bool enabled, double now) {
    if (enabled == autoPlay) return;
    autoPlay = enabled;
    restartAt = null;
    _anchor = now;
    _frozenAt = enabled && (!isActive || !isVisible || isQuiet || isEditing)
        ? now
        : null;
  }

  void setEditing(bool editing, double now) {
    if (editing == isEditing) return;
    if (editing) {
      _pressFrame = null;
      _clearPress();
      _freeze(now);
      isEditing = true;
    } else {
      cancelDrag(now);
      isEditing = false;
      _anchor = now;
      _frozenAt = (!isActive || !isVisible || isQuiet) ? now : null;
      restartAt = autoPlay ? now + 2 : null;
    }
  }

  /// A touch-owned pending press, in idle or during the demonstration.
  void beginPress(int id, double y, int owner, double now) {
    if (!isActive || !isVisible) return;
    if (_pressOwner != null) {
      if (_pressOwner == owner) return;
      cancelDrag(now);
      return;
    }
    if (isDragging) return;
    if (!isEditing && autoPlay && !isQuiet) {
      final f = PwbFrame();
      final restart = restartAt;
      if (restart != null && now < restart) {
        _M.rest(order, f);
      } else {
        _M.sample(math.max(0, now - _anchor), order, f);
      }
      _pressFrame = f;
      _freeze(now);
    } else {
      _pressFrame = null;
    }
    _pressID = id;
    _pressOwner = owner;
    _pressStartedAt = now;
    dragY = y;
  }

  /// The same owner held for 320 ms: enters edit mode and lifts the card.
  void beginDrag(int id, double y, int owner, double now) {
    if (!isActive || !isVisible || isDragging) return;
    final started = _pressStartedAt;
    if (_pressID != id || _pressOwner != owner || started == null) return;
    if (now - started < _M.longPress - 1e-6) return;
    final visible = _pressFrame;
    final visual = List<int>.of(visible?.order ?? order);
    final index = visual.indexOf(id);
    if (index < 0) return;
    isEditing = true;
    _dragOrigin = List.of(order);
    _dragVisual = visual;
    _dragSlots = Float64List(3);
    _M.slots(visual, _dragSlots!);
    dragged = id;
    _dragOwner = owner;
    candidateIndex = index;
    final visibleY = visible?.cardY[id] ?? _M.slotY[index];
    _pointerOffset = y - visibleY;
    dragY = y;
    _pressFrame = null;
    _transition = null;
  }

  /// Returns true when the candidate slot changed.
  bool updateDrag(double y, int owner, double now) {
    final current = candidateIndex;
    if (!isDragging || _dragOwner != owner || current == null) return false;
    dragY = y;
    final center = y - _pointerOffset;
    var target = current;
    while (target < 2) {
      final boundary = (_M.slotY[target] + _M.slotY[target + 1]) / 2;
      if (center > boundary + _M.targetHysteresis) {
        target++;
      } else {
        break;
      }
    }
    while (target > 0) {
      final boundary = (_M.slotY[target - 1] + _M.slotY[target]) / 2;
      if (center < boundary - _M.targetHysteresis) {
        target--;
      } else {
        break;
      }
    }
    if (target == current) return false;
    candidateIndex = target;
    _retargetDrag(now, isQuiet);
    return true;
  }

  /// Ends the touch: drops the dragged card (true when the order changed) or finishes a short press.
  bool endDrag(int owner, double now) {
    if (_pressOwner != owner) return false;
    final id = dragged, target = candidateIndex;
    if (id < 0 || _dragOwner != owner || target == null) {
      _finishShortPress(now);
      return false;
    }
    final current = _sampledPositions(now);
    final rotation = _currentDragRotation;
    final center = (dragY ?? _pointerOffset) - _pointerOffset;
    final original = _dragOrigin ?? List.of(order);
    final visual = _dragVisual ?? original;
    final scale = isQuiet ? 1.0 : 1.025, shadow = isQuiet ? 4.0 : 14.0;
    if (center < _M.slotY[0] - _M.outsideCancelDistance ||
        center > _M.slotY[2] + 62 + _M.outsideCancelDistance) {
      order = List.of(original);
      _clearGesture();
      _begin(
        current,
        _slotsOf(original),
        now,
        settling: true,
        selected: id,
        scale: scale,
        shadow: shadow,
        rotation: rotation,
      );
      return false;
    }
    final updated = List.of(original);
    if (visual.indexOf(id) != target) {
      updated.remove(id);
      updated.insert(math.min(target, updated.length), id);
    }
    final changed = !_same(updated, original);
    order = updated;
    _clearGesture();
    _begin(
      current,
      _slotsOf(updated),
      now,
      settling: true,
      selected: id,
      scale: scale,
      shadow: shadow,
      rotation: rotation,
    );
    return changed;
  }

  /// Cancels a live drag or a pending press and animates back to the committed positions.
  void cancelDrag(double now) {
    if (!hasPendingPress && !isDragging) return;
    final current = _sampledPositions(now);
    final original = _dragOrigin ?? List.of(order);
    final wasEditing = isEditing;
    final selected = dragged;
    final scale = selected < 0 || isQuiet ? 1.0 : 1.025;
    final shadow = selected < 0 || isQuiet ? 4.0 : 14.0;
    final rotation = selected < 0 ? 0.0 : _currentDragRotation;
    order = List.of(original);
    _clearGesture();
    if (isActive && isVisible) {
      _begin(
        current,
        _slotsOf(order),
        now,
        settling: true,
        selected: selected,
        scale: scale,
        shadow: shadow,
        rotation: rotation,
      );
    } else {
      _transition = null;
    }
    if (!wasEditing && autoPlay) {
      restartAt = now + 2;
      _anchor = now;
      _frozenAt = null;
    }
  }

  /// Moves a card one slot (accessibility and the Customize page). True when it moved.
  bool move(int id, int offset, double now) {
    final current = order.indexOf(id);
    if (!isEditing || isDragging || offset == 0 || current < 0) return false;
    final from = _sampledPositions(now);
    final target = (current + offset).clamp(0, 2);
    if (target == current) return false;
    final updated = List.of(order)
      ..removeAt(current)
      ..insert(target, id);
    order = updated;
    _begin(from, _slotsOf(updated), now, settling: true);
    return true;
  }

  /// A touch on the pit stop or the sticker: the demo rests until [until], then restarts after 2 s.
  void holdDemo(double until) {
    if (isEditing) return;
    restartAt = autoPlay ? until + _M.restartDelay : null;
  }

  void done(double now) {
    if (!isEditing) return;
    if (isDragging || hasPendingPress) cancelDrag(now);
    isEditing = false;
    _clearPress();
    _anchor = now;
    _frozenAt = (!isActive || !isVisible || isQuiet) ? now : null;
    restartAt = autoPlay ? now + 2 : null;
  }

  /// The frame at [now], written into [out].
  void frame(double now, PwbFrame out) {
    if (isDragging || isEditing || _transition != null || hasPendingPress) {
      final pf = _pressFrame;
      if (pf != null && !isDragging) {
        out.copyFrom(pf);
      } else {
        _M.rest(order, out);
        out.handles = isEditing ? 1 : 0;
      }
      final slots = _dragSlots;
      if (isDragging && slots != null) {
        for (var i = 0; i < 3; i++) {
          out.cardY[i] = slots[i];
        }
      }
      final tr = _transition;
      if (tr != null) {
        tr.sample(now, out.cardY, null, out.cardOpacity);
        final progress = _M.smooth((now - tr.startedAt) / tr.duration);
        out
          ..selected = tr.selected
          ..selectedScale = tr.scaleFrom + (1 - tr.scaleFrom) * progress
          ..shadowRadius = tr.shadowFrom + (4 - tr.shadowFrom) * progress
          ..rotation = tr.rotationFrom * (1 - progress);
        if (now - tr.startedAt >= tr.duration) _transition = null;
      }
      final y = dragY;
      if (isDragging && y != null) {
        final candidate = _candidateOrder();
        for (var i = 0; i < 3; i++) {
          out.order[i] = candidate[i];
        }
        out
          ..selected = dragged
          ..selectedScale = isQuiet ? 1 : 1.025
          ..shadowRadius = isQuiet ? 4 : 14
          ..rotation = _currentDragRotation;
        out.cardY[dragged] = y - _pointerOffset;
      }
      out.isDemo = false;
      return;
    }
    if (!isActive || !isVisible || isQuiet || !autoPlay || _frozenAt != null) {
      _M.rest(order, out);
      return;
    }
    final restart = restartAt;
    if (restart != null) {
      if (now < restart) {
        _M.rest(order, out);
        return;
      }
      _anchor = now;
      restartAt = null;
    }
    _M.sample(math.max(0, now - _anchor), order, out);
  }

  /// Loop time the demo would show at [now] (for a frozen preview of the loop).
  void setLoopTime(double loopTime, double now) => _anchor = now - loopTime;

  // MARK: private

  static bool _same(List<int> a, List<int> b) =>
      a[0] == b[0] && a[1] == b[1] && a[2] == b[2];

  static Float64List _slotsOf(List<int> order) {
    final out = Float64List(3);
    _M.slots(order, out);
    return out;
  }

  List<int> _candidateOrder() {
    final c = candidateIndex;
    if (dragged < 0 || c == null) return order;
    final result = List.of(_dragVisual ?? order);
    if (!result.remove(dragged)) return order;
    result.insert(math.min(c, result.length), dragged);
    return result;
  }

  Float64List _sampledPositions(double now) {
    final result = Float64List(3);
    final tr = _transition;
    final slots = _dragSlots;
    if (tr != null) {
      tr.sample(now, result, null, null);
    } else if (isDragging && slots != null) {
      result.setAll(0, slots);
    } else {
      _M.slots(_dragVisual ?? order, result);
    }
    final pf = _pressFrame;
    if (pf != null && !isDragging) result.setAll(0, pf.cardY);
    final y = dragY;
    if (dragged >= 0 && y != null) result[dragged] = y - _pointerOffset;
    return result;
  }

  void _retargetDrag(double now, bool quiet) {
    if (!isDragging) return;
    final from = _sampledPositions(now);
    final velocity = Float64List(3);
    final tr = _transition;
    if (tr != null) tr.sample(now, null, velocity, null);
    final targets = _slotsOf(_candidateOrder());
    from[dragged] = double.nan;
    velocity[dragged] = double.nan;
    targets[dragged] = double.nan;
    _begin(
      from,
      targets,
      now,
      settling: false,
      quiet: quiet,
      velocity: velocity,
    );
    _dragSlots = _slotsOf(_candidateOrder());
  }

  void _begin(
    Float64List from,
    Float64List to,
    double now, {
    required bool settling,
    bool? quiet,
    Float64List? velocity,
    int selected = -1,
    double scale = 1,
    double shadow = 4,
    double rotation = 0,
  }) {
    var moving = false;
    for (var id = 0; id < 3; id++) {
      final a = !from[id].isNaN
          ? from[id]
          : (!to[id].isNaN ? to[id] : _M.slotY[0]);
      final b = !to[id].isNaN
          ? to[id]
          : (!from[id].isNaN ? from[id] : _M.slotY[0]);
      if ((a - b).abs() > .001) moving = true;
    }
    final selectedMoves =
        selected >= 0 &&
        ((scale - 1).abs() > .001 ||
            (shadow - 4).abs() > .001 ||
            rotation.abs() > .001);
    if (!moving && !selectedMoves) {
      _transition = null;
      return;
    }
    final useQuiet = quiet ?? isQuiet;
    _transition = _Transition(
      from: from,
      to: to,
      velocity: velocity ?? (Float64List(3)..fillRange(0, 3, double.nan)),
      startedAt: now,
      duration: useQuiet ? _M.quietReflowDuration : _M.springSettleDuration,
      stiffness: settling ? _M.settleStiffness : _M.reflowStiffness,
      damping: settling ? _M.settleDamping : _M.reflowDamping,
      mass: settling ? _M.settleMass : _M.reflowMass,
      quietFade: useQuiet,
      selected: selected,
      scaleFrom: scale,
      shadowFrom: shadow,
      rotationFrom: rotation,
    );
  }

  void _finishShortPress(double now) {
    if (!hasPendingPress) return;
    final from = _sampledPositions(now);
    final source = _pressFrame;
    _clearGesture();
    _begin(
      from,
      _slotsOf(order),
      now,
      settling: true,
      selected: source?.selected ?? -1,
      scale: source?.selectedScale ?? 1,
      shadow: source?.shadowRadius ?? 4,
      rotation: source?.rotation ?? 0,
    );
    if (autoPlay) {
      restartAt = now + 2;
      _anchor = now;
      _frozenAt = null;
    }
  }

  void _cancelImmediately() {
    order = List.of(_dragOrigin ?? order);
    _clearGesture();
    _transition = null;
  }

  void _clearGesture() {
    dragged = -1;
    dragY = null;
    candidateIndex = null;
    _dragOwner = null;
    _dragOrigin = null;
    _dragVisual = null;
    _dragSlots = null;
    _pointerOffset = 0;
    _pressFrame = null;
    _clearPress();
  }

  void _clearPress() {
    _pressID = -1;
    _pressOwner = null;
    _pressStartedAt = null;
  }

  double get _currentDragRotation {
    final y = dragY, c = candidateIndex;
    if (y == null || c == null || isQuiet) return 0;
    return ((y - (_M.slotY[c] + _pointerOffset)) * _M.rotationPerPoint).clamp(
      -_M.maxRotation,
      _M.maxRotation,
    );
  }

  void _freeze(double now) => _frozenAt ??= now;

  void _unfreezeIfEligible(double now, {bool shift = true}) {
    if (!isActive || !isVisible || isQuiet || isEditing) return;
    final frozen = _frozenAt;
    if (frozen == null) return;
    final pause = math.max(0.0, now - frozen);
    _anchor += pause;
    final r = restartAt;
    if (r != null) restartAt = r + pause;
    if (shift) _transition?.startedAt += pause;
    _frozenAt = null;
  }
}
