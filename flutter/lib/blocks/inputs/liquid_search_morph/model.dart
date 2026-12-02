import 'package:flutter/animation.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

typedef _M = LiquidSearchMorphMetrics;

enum _Step {
  pillPulse,
  open,
  type,
  cancelPulse,
  close,
  loop,
  closeEnd,
  keyboard,
  resume,
}

class _Timer {
  _Timer(this.at, this.step, [this.arg = 0, this.script = false]);
  final double at;
  final _Step step;
  final int arg;
  final bool script;
}

/// A result tile under the bar: where it is in the grid, when it popped in, the flows it is on
/// (SwiftUI's interpolating springs add up when retargeted in flight) and when it started to go.
class LiquidSearchMorphTile {
  LiquidSearchMorphTile(this.piece, this.index, this.appearAt, this.delay);
  final int piece;
  int index;
  final double appearAt, delay;
  final moves = <(double, double, double)>[]; // (columns, rows, start)
  double goneAt = -1, goneFrom = 1;
}

/// Swift's `LiquidSearchMorph` state on the block's own clock: the morph and press tweens, the
/// autoplay script and the view's own delayed work as one time-sorted timer list (each fires at its
/// own time), the sheet's pop/flow/fade starts. Closed forms throughout, so a still is a fresh model
/// advanced to t in one call.
class LiquidSearchMorphModel {
  LiquidSearchMorphModel({this.autoPlay = true, this.script = 'air'});

  /// Autoplay as the block may use it (off under Reduce Motion).
  bool autoPlay;
  final String script;
  bool still = false;

  double clock = 0;
  bool opened = false, closing = false, playing = false, focused = false;
  String query = '';
  List<int> results = const [];
  final morph = LiquidSearchMorphTween(0);
  final pillPress = LiquidSearchMorphTween(0);
  final cancelPress = LiquidSearchMorphTween(0);
  double _origin = 0, _motionEnds = -1;
  final _timers = <_Timer>[];

  /// When the recent/popular list appeared and started to go (-1: never).
  double suggestAt = -1, suggestGoneAt = -1;

  /// When "Try a shape, a scent or a colour." appeared.
  double emptyAt = -1;

  /// Tiles shown or fading, keyed by piece index; [resultsGen] counts new result views.
  final tiles = <int, LiquidSearchMorphTile>{};
  int resultsGen = 0;

  /// Bumped when the widget tree must change (opened, query, results).
  int structure = 0;

  // Effects for the widget, taken once.
  bool wantFocus = false, wantUnfocus = false;
  int haptics = 0;
  final searched = <String>[];

  bool get moving => playing || _timers.isNotEmpty || clock < _motionEnds;

  /// The script's first frame: autoplay from t = 0.
  void start() {
    if (autoPlay && !playing) _play(clock);
  }

  void _kick(double until) {
    if (until > _motionEnds) _motionEnds = until;
  }

  void _add(_Timer timer) => _timers.add(timer);

  void advance(double dt) {
    final target = clock + dt;
    while (true) {
      _Timer? next;
      for (final timer in _timers) {
        if (timer.at <= target + 1e-9 && (next == null || timer.at < next.at))
          next = timer;
      }
      if (next == null) break;
      _timers.remove(next);
      if (next.at > clock) clock = next.at;
      _run(next);
    }
    if (target > clock) clock = target;
    _prune();
  }

  void _run(_Timer timer) {
    switch (timer.step) {
      case _Step.pillPulse:
        _pulse(pillPress);
      case _Step.open:
        openUp(byUser: false);
      case _Step.type:
        _type(script.substring(0, timer.arg));
      case _Step.cancelPulse:
        _pulse(cancelPress);
      case _Step.close:
        close(byUser: false);
      case _Step.loop:
        _schedule(_origin + _M.loop);
      case _Step.closeEnd:
        closing = false;
        opened = false;
        _setQuery('');
        structure++;
        _updateResume();
      case _Step.keyboard:
        if (opened && !closing) wantFocus = true;
      case _Step.resume:
        _play(clock);
    }
  }

  void _play(double at) {
    playing = true;
    _schedule(at);
    _updateResume();
  }

  /// Every step is timed from the start of its loop, so the period never drifts.
  void _schedule(double origin) {
    _origin = origin;
    _add(_Timer(origin + _M.openAt - _M.press, _Step.pillPulse, 0, true));
    _add(_Timer(origin + _M.openAt, _Step.open, 0, true));
    for (var i = 0; i < script.length; i++) {
      _add(_Timer(origin + _M.typeAt + i * _M.key, _Step.type, i + 1, true));
    }
    _add(_Timer(origin + _M.closeAt - _M.press, _Step.cancelPulse, 0, true));
    _add(_Timer(origin + _M.closeAt, _Step.close, 0, true));
    _add(_Timer(origin + _M.loop, _Step.loop, 0, true));
  }

  /// A touch takes over: the script stops where it is.
  void takeOver() {
    if (!playing) return;
    playing = false;
    _timers.removeWhere((t) => t.script);
    _updateResume();
  }

  /// Once the search is closed and left alone for 4 s, the loop starts over.
  void _updateResume() {
    _timers.removeWhere((t) => t.step == _Step.resume);
    if (autoPlay && !playing && !opened)
      _add(_Timer(clock + _M.resumeAfter, _Step.resume));
  }

  /// Stops the script for good (Reduce Motion), the search left as it is.
  void stopAutoplay() {
    autoPlay = false;
    takeOver();
    _updateResume();
  }

  void _pulse(LiquidSearchMorphTween press) {
    press.retarget(1, clock, .09, then: (0, .22));
    _kick(press.end);
  }

  void pressPill(bool down) {
    pillPress.retarget(down ? 1 : 0, clock, down ? .09 : .2);
    _kick(pillPress.end);
  }

  void openUp({required bool byUser}) {
    if (opened) return;
    opened = true;
    structure++;
    if (byUser) haptics++;
    morph.retarget(1, clock, _M.openDuration, linear: true);
    _kick(morph.end);
    _showSuggestions();
    // The keyboard comes up once the bar has landed, so it does not race the morph.
    if (byUser) _add(_Timer(clock + _M.openDuration * .75, _Step.keyboard));
    _updateResume();
  }

  void close({required bool byUser}) {
    if (!opened || closing) return;
    closing = true;
    if (byUser) haptics++;
    wantUnfocus = true;
    morph.retarget(0, clock, _M.closeDuration, linear: true);
    _kick(morph.end);
    // What the search showed goes once the pill is whole again.
    _add(_Timer(clock + _M.closeDuration, _Step.closeEnd));
  }

  /// A person typed, picked a chip or cleared the field.
  void type(String text) {
    takeOver();
    _type(text);
  }

  void _type(String text) {
    if (text == query) return;
    _setQuery(text);
    searched.add(text);
    structure++;
  }

  void _showSuggestions() {
    suggestAt = clock;
    suggestGoneAt = -1;
    _kick(
      clock +
          .42 +
          LiquidSearchMorphCatalog.popular.length * _M.chipStagger +
          _M.pop.settle,
    );
  }

  void _setQuery(String text) {
    final was = query;
    query = text;
    if (!opened) {
      results = const [];
      tiles.clear();
      suggestAt = suggestGoneAt = emptyAt = -1;
      return;
    }
    if (text.isEmpty) {
      results = const [];
      tiles.clear();
      emptyAt = -1;
      _showSuggestions();
      return;
    }
    if (was.isEmpty) {
      // The suggestions fade out while a new results view pops its tiles in.
      if (suggestAt >= 0) {
        suggestGoneAt = clock;
        _kick(clock + .15);
      }
      tiles.clear();
      resultsGen++;
    }
    final next = LiquidSearchMorphCatalog.search(text);
    final wasEmpty = results.isEmpty;
    results = next;
    // "Try a shape…" fades in when the matches run out; a new results view shows it at once.
    if (was.isEmpty) {
      emptyAt = -1;
    } else if (next.isEmpty && !wasEmpty) {
      emptyAt = clock;
      _kick(clock + .2);
    }
    for (final tile in tiles.values) {
      if (tile.goneAt < 0 && !next.contains(tile.piece)) {
        tile.goneFrom = tileAlpha(tile, clock);
        tile.goneAt = clock;
        _kick(clock + .16);
      }
    }
    for (var i = 0; i < next.length; i++) {
      final piece = next[i];
      final tile = tiles[piece];
      if (tile == null || tile.goneAt >= 0) {
        final delay = (i < 6 ? i : 6) * _M.tileStagger;
        tiles.remove(piece);
        tiles[piece] = LiquidSearchMorphTile(piece, i, clock, delay);
        _kick(clock + delay + _M.pop.settle);
      } else if (tile.index != i) {
        tile.moves.add((
          (i % 2 - tile.index % 2).toDouble(),
          (i ~/ 2 - tile.index ~/ 2).toDouble(),
          clock,
        ));
        tile.index = i;
        _kick(clock + _M.flow.settle);
      }
    }
  }

  void _prune() {
    tiles.removeWhere((_, t) => t.goneAt >= 0 && clock - t.goneAt >= .16);
    for (final tile in tiles.values) {
      tile.moves.removeWhere((m) => clock - m.$3 >= _M.flow.settle);
    }
    if (suggestGoneAt >= 0 && clock - suggestGoneAt >= .15)
      suggestAt = suggestGoneAt = -1;
  }

  // MARK: what the frame shows

  static const _easeInOut = Cubic(.42, 0, .58, 1);

  /// A chip, a row or a tile popping in: (scale, dy, opacity) [delay] s after [at].
  (double, double, double) pop(double at, double delay, double now) {
    if (at < 0) return (1, 0, 0);
    if (still) return (1, 0, ease(_easeInOut, (now - at) / .3));
    final u = _M.pop.unit(now - at - delay);
    final scale = .84 + .16 * u;
    final dy = 10 * (1 - u);
    return (scale, dy, ease(lsmInOutQuad, (now - at - delay) / .2));
  }

  double tileAlpha(LiquidSearchMorphTile tile, double now) {
    var alpha = pop(tile.appearAt, tile.delay, now).$3;
    if (tile.goneAt >= 0)
      alpha = tile.goneFrom * (1 - ease(_easeInOut, (now - tile.goneAt) / .16));
    return alpha;
  }

  /// The tile's grid place in (columns, rows), flowing on its springs.
  (double, double) tilePlace(LiquidSearchMorphTile tile, double now) {
    var col = (tile.index % 2).toDouble(), row = (tile.index ~/ 2).toDouble();
    if (still) return (col, row);
    for (final (dc, dr, start) in tile.moves) {
      final rest = 1 - _M.flow.unit(now - start);
      col -= dc * rest;
      row -= dr * rest;
    }
    return (col, row);
  }

  /// The suggestions' own opacity (they fade out when a query starts).
  double suggestAlpha(double now) {
    if (suggestAt < 0) return 0;
    if (suggestGoneAt < 0) return 1;
    return 1 - ease(_easeInOut, (now - suggestGoneAt) / .15);
  }

  double emptyAlpha(double now) =>
      emptyAt < 0 ? 1 : ease(_easeInOut, (now - emptyAt) / .2);
}
