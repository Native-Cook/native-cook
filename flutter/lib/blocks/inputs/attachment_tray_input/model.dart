import 'dart:math' as math;

import 'package:flutter/animation.dart';

import 'motion.dart';

typedef _M = AttachmentTrayInputMotion;

/// One chip in the tray; a chip on its way out stays until it has shrunk (0.45 s).
class TrayEntry {
  TrayEntry(this.id, this.file, this.natural);
  final int id;
  final AttachmentTrayInputFile file;

  /// The chip's own width (icon, name up to 118 pt, cross, paddings).
  final double natural;
  final room = TrayAnim(0), drop = TrayAnim(0), gone = TrayAnim(0);

  /// The grey of a held chip, and its cross's press scale.
  final fill = TrayAnim(0), cross = TrayAnim(1);
  double? leftAt;
  bool get leaving => leftAt != null;
}

/// The composer's state on the block's clock: SwiftUI's `@State` plus every animation it starts,
/// and the autoplay script (Swift's `play()`), run at each step's own moment.
class TrayModel {
  TrayModel(this.files, this.measure, {this.reduced = false});

  final List<AttachmentTrayInputFile> files;

  /// The width of a chip's name at 14 pt medium.
  final double Function(String) measure;
  bool reduced;

  final entries = <TrayEntry>[];
  int serial = 0, nextFile = 0;
  final tray = TrayAnim(0);
  int tool = 0;
  final toolX = TrayAnim(0);
  final toolInk = [TrayAnim(1), TrayAnim(0), TrayAnim(0)];
  final scroll = TrayAnim(0);

  AttachmentTrayInputFile? previewed;
  double previewLeft = 0, previewOrigin = 40;
  bool previewOpen = false;
  final card = TrayAnim(0);
  final rows = [TrayAnim(0), TrayAnim(0), TrayAnim(0)];

  final addPress = TrayAnim(1),
      modelPress = TrayAnim(1),
      sendPress = TrayAnim(1);
  final sendInk = TrayAnim(0);

  /// The script's finger, and a real one holding a chip.
  bool heldAdd = false;
  int? heldChip, heldCross, holding;

  // The script.
  bool playing = false;
  double loopStart = 0;
  int _step = 0;

  Iterable<TrayEntry> get attached => entries.where((e) => !e.leaving);
  bool get trayOpen => entries.any((e) => !e.leaving);

  // MARK: actions (Swift's, at a moment of the clock)

  TrayEntry? attach(double now) {
    if (files.isEmpty) return null;
    final file = files[nextFile % files.length];
    nextFile++;
    serial++;
    final natural =
        8.0 + 18 + 6 + math.min(measure(file.name), _M.nameMax) + 26 + 3;
    final entry = TrayEntry(serial, file, natural);
    entries.insert(0, entry);
    if (reduced) {
      entry.room.timingTo(1, now, Curves.easeOut, .2);
      entry.drop.timingTo(1, now, Curves.easeOut, .2);
    } else {
      entry.room.springTo(1, now, 300, 26);
      entry.drop.springTo(1, now, 380, 20, delay: .06);
    }
    // A new chip lands at the front, so the row goes back to its start.
    scroll.timingTo(0, now, Curves.easeOut, .25);
    _trayChanged(now);
    return entry;
  }

  void leave(int id, double now) {
    for (final e in entries) {
      if (e.id != id || e.leaving) continue;
      e.leftAt = now;
      e.gone.timingTo(1, now, Curves.easeIn, .18);
      e.room.timingTo(0, now, _M.settle, .3, delay: .08);
    }
    _trayChanged(now);
  }

  void _trayChanged(double now) {
    final open = trayOpen;
    if (reduced) {
      tray.timingTo(open ? 1 : 0, now, Curves.easeOut, .2);
    } else if (open) {
      tray.springTo(1, now, 320, 24);
    } else {
      tray.timingTo(0, now, _M.settle, .3, delay: _M.foldDelay);
    }
  }

  /// Drops chips that have finished leaving.
  void prune(double now) =>
      entries.removeWhere((e) => e.leftAt != null && now - e.leftAt! >= .45);

  /// Where [entry] sits in the composer's space (its own width, before scale and drop).
  double chipX(TrayEntry entry, double now) {
    var x = _M.pad + _M.trayInset - scroll.at(now);
    for (final e in entries) {
      if (identical(e, entry)) return x;
      x += math.max(0, (e.natural + _M.chipGap) * e.room.at(now));
    }
    return x;
  }

  /// The row's full width, for the scroll range.
  double contentWidth(double now) {
    var w = _M.trayInset;
    for (final e in entries) {
      w += math.max(0, (e.natural + _M.chipGap) * e.room.at(now));
    }
    return w;
  }

  void openPreview(int id, double now) {
    TrayEntry? entry;
    for (final e in entries) {
      if (e.id == id) entry = e;
    }
    if (entry == null) return;
    final x = chipX(entry, now);
    previewLeft = (x - 6).clamp(0.0, _M.width - _M.previewWidth);
    previewOrigin = (x + entry.natural / 2 - previewLeft).clamp(
      0.0,
      _M.previewWidth,
    );
    previewed = entry.file;
    previewOpen = true;
    if (reduced) {
      card.timingTo(1, now, Curves.easeOut, .2);
    } else {
      card.springTo(1, now, 320, 24);
    }
    for (var i = 0; i < 3; i++) {
      rows[i].timingTo(1, now, Curves.easeOut, .26, delay: .1 + i * .06);
    }
  }

  void closePreview(double now) {
    previewOpen = false;
    card.timingTo(
      0,
      now,
      reduced ? Curves.easeOut : Curves.easeIn,
      reduced ? .2 : _M.retract,
    );
    for (final r in rows) {
      r.timingTo(0, now, Curves.easeOut, .1);
    }
  }

  void setTool(int slot, double now) {
    tool = slot;
    if (reduced) {
      toolX.timingTo(slot * _M.tool, now, Curves.easeOut, .2);
    } else {
      toolX.springTo(slot * _M.tool, now, 420, 30);
    }
    for (var i = 0; i < 3; i++) {
      toolInk[i].timingTo(i == slot ? 1 : 0, now, Curves.easeOut, .2);
    }
  }

  /// A button dips under a finger (`AttachmentTrayInputPress`).
  static void press(
    TrayAnim anim,
    bool down,
    double now, {
    double scale = .92,
  }) => anim.timingTo(down ? scale : 1, now, _M.settle, .13);

  void setHeldAdd(bool down, double now) {
    heldAdd = down;
    press(addPress, down, now);
  }

  /// Re-aims every chip's grey and cross after a hold changed.
  void chipsChanged(double now, {int? pressedCross}) {
    for (final e in entries) {
      e.fill.timingTo(
        e.id == heldChip || e.id == holding ? 1 : 0,
        now,
        Curves.easeOut,
        .15,
      );
      press(e.cross, e.id == heldCross || e.id == pressedCross, now, scale: .8);
    }
  }

  void canSendChanged(bool canSend, double now) =>
      sendInk.timingTo(canSend ? 1 : 0, now, Curves.easeOut, .2);

  // MARK: the script

  static final _script = <(double, int)>[
    for (final at in _M.addAt) ...[(at - _M.pressLead, 0), (at, 1)],
    (_M.holdAt, 2),
    (_M.holdAt + _M.holdTime, 3),
    (_M.releaseAt, 4),
    for (final at in _M.removeAt) ...[(at - _M.pressLead, 5), (at, 6)],
    (_M.loop, 7),
  ];

  void startLoop(double now) {
    playing = true;
    loopStart = now;
    _step = 0;
    nextFile = 0;
  }

  /// Runs every scripted step due by [now], each at its own moment.
  void run(double now, bool Function() canSend) {
    while (playing && loopStart + _script[_step].$1 <= now + 1e-9) {
      final (at, action) = _script[_step];
      final time = loopStart + at;
      switch (action) {
        case 0:
          setHeldAdd(true, time);
        case 1:
          setHeldAdd(false, time);
          attach(time);
        case 2:
          heldChip = attached.firstOrNull?.id;
          chipsChanged(time);
        case 3:
          final id = heldChip;
          if (id != null) openPreview(id, time);
        case 4:
          heldChip = null;
          chipsChanged(time);
          closePreview(time);
        case 5:
          heldCross = attached.firstOrNull?.id;
          chipsChanged(time);
        case 6:
          final id = heldCross;
          heldCross = null;
          chipsChanged(time);
          if (id != null) leave(id, time);
        default:
          loopStart = time;
          _step = -1;
          nextFile = 0;
      }
      _step++;
      canSendChanged(canSend(), time);
      prune(time);
    }
  }

  /// Any touch takes the composer away from the script.
  void stopScript(double now) {
    if (!playing) return;
    playing = false;
    setHeldAdd(false, now);
    heldChip = null;
    heldCross = null;
    chipsChanged(now);
    closePreview(now);
  }

  bool settled(double now) {
    if (!tray.settled(now) ||
        !toolX.settled(now) ||
        !scroll.settled(now) ||
        !card.settled(now))
      return false;
    if (!addPress.settled(now) ||
        !modelPress.settled(now) ||
        !sendPress.settled(now) ||
        !sendInk.settled(now)) {
      return false;
    }
    for (final a in toolInk) {
      if (!a.settled(now)) return false;
    }
    for (final a in rows) {
      if (!a.settled(now)) return false;
    }
    for (final e in entries) {
      if (e.leaving ||
          !e.room.settled(now) ||
          !e.drop.settled(now) ||
          !e.fill.settled(now) ||
          !e.cross.settled(now)) {
        return false;
      }
    }
    return true;
  }
}
