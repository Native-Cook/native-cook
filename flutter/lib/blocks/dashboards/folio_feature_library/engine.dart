import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/paint_kit.dart';
import 'motion.dart';

// The behaviour of the block (FolioFeatureLibraryEngine*.swift): the React component's state,
// effects and timers on a clock the engine steps itself. Every timer is an entry in a queue
// ordered by time and `advance` runs them up to a moment, each at its own time, so every frame is
// a function of the loop time: `previewTime` is one `advance` from zero, and the loop plays the
// same way from the real clock.

/// The block's scroll views.
enum FflScroller {
  outer,
  carousel,
  categories,
  library,
  detail,
  topics,
  notice,
}

/// Text measures the engine needs (chip widths, the header's height, a book card's height),
/// supplied by the widget so they match what it lays out.
abstract class FflMetrics {
  double textWidth(String text, double size, FontWeight weight);
  double sectionTitleHeight(double factor);
  double introHeight(int feature);
  double bookCardHeight();
}

/// A scripted `scrollTo`: from where the view is to a target (infinity = `scrollToEnd`).
class _ScrollMotion {
  _ScrollMotion(this.from, this.to, this.start, this.duration);
  final double from, to, start, duration;

  double value(double time, double? limit) {
    final top = limit ?? 1e5;
    final target = to < top ? to : top;
    final origin = from < top ? from : top;
    if (duration <= 0) return target < 0 ? 0 : target;
    final eased = FflCurve.systemEaseInOut.value((time - start) / duration);
    final v = origin + (target - origin) * eased;
    return v < 0 ? 0 : v;
  }

  bool done(double time) => duration <= 0 || time >= start + duration;
}

typedef _Deps = (
  int?,
  int?,
  int?,
  int?,
  bool,
  bool,
  bool,
  bool,
  bool,
  String?,
  FflScreen,
  bool,
  bool,
  bool,
  bool,
);

class _Scheduled {
  _Scheduled(this.id, this.time, this.action);
  final int id;
  final double time;
  final void Function() action;
}

class _Pending {
  _Pending(this.id, this.deadline);
  final int id;
  final double deadline;
}

class _Opening {
  _Opening(this.id, this.startedAt, this.duration);
  final int id;
  final double startedAt, duration;
  double get deadline => startedAt + duration;
}

class _Generation {
  _Generation(
    this.id,
    this.deadline,
    this.topics,
    this.notifyHost,
    this.coverDelay,
  );
  final int id;
  final double deadline, coverDelay;
  final List<String> topics;
  final bool notifyHost;
}

/// Where a chip sits in the sheet's wrapping row.
class FflChip {
  FflChip(this.x, this.y, this.width);
  double x, y, width;
}

/// A scroll the system animates itself (`scrollTo` from a handler).
class FflDirect {
  FflDirect(this.target, this.toEnd, this.animated);
  final double target;
  final bool toEnd, animated;
}

class FflEngine {
  FflEngine(this.metrics);
  final FflMetrics metrics;

  static const double loop = 39;
  static const chipKeyAdd = '__add';

  // MARK: configuration and environment

  bool autoPlay = true;
  bool frozen = false;
  void Function(List<String>)? onBookCreated;
  double width = 393, height = 852, insetTop = 62, insetBottom = 34;
  double typeScale = 1;
  bool reduced = false;
  double keyboardHeight = 0;
  bool foreground = true;

  double get cardWidth => 248 < width * .63 ? 248 : width * .63;

  /// The user's text size, capped where React Native sets `maxFontSizeMultiplier`.
  double factor([double? maxScale]) =>
      maxScale != null && typeScale > maxScale ? maxScale : typeScale;

  // MARK: clock and timers

  double clock = 0;
  final _queue = <_Scheduled>[];
  int _nextId = 1, _nextOperation = 1;

  // MARK: React state

  FflScreen screen = FflScreen.explore;
  bool topicsOpen = false;
  List<String> selected = [];
  String customTopic = '';
  bool topicInputActive = false;
  bool generating = false, generated = false, coverReady = false;
  bool detailReady = false, saved = false;
  FflBook selectedBook = FflBook.noticing;
  List<FflBook> bookmarks = [];
  bool manual = false;
  String activeCategory = 'Health & Fitness';
  bool addingTopic = false, authorReady = false;
  String? notice;
  int feature = 0;
  double introHeight = 310;
  _Opening? _opening;
  _Generation? _generation;
  _Pending? _coverOperation, _detailOperation;

  // MARK: refs

  FflOrigin returnOrigin = FflOrigin.feature;
  int returnIndex = 0;
  bool userOwned = false, touching = false;
  final dragging = <FflScroller>{};

  // MARK: shared values

  final appProgress = FflTween();
  final detailProgress = FflTween();
  final headerCollapse = FflTween();
  final sheet = FflTween();
  final noticeFade = FflTween();
  double scrollY = 0;

  /// The frame the app surface opens from and closes to.
  Rect origin = const Rect.fromLTWH(16, 137, 248, 292);
  bool originIsDefault = true;
  double loaderLast = 0;
  bool _shimmerRunning = false;
  double _shimmerFrom = 0, _shimmerStart = 0, _shimmerFrozen = 0;

  // MARK: effect timers

  int? _openingTimer, _generationTimer, _coverTimer, _detailTimer;
  int? _authorTimer, _resumeTimer, _headerTimer;
  final _scriptTimers = <int>[];

  // MARK: scrolling

  final offsets = Float64List(FflScroller.values.length);
  final limits = List<double?>.filled(FflScroller.values.length, null);
  final _motions = List<_ScrollMotion?>.filled(FflScroller.values.length, null);

  /// Scroll views whose offset the engine has written since the widget last applied them.
  final dirty = List<bool>.filled(FflScroller.values.length, false);
  final directs = List<FflDirect?>.filled(FflScroller.values.length, null);

  /// Overrides for the frame of a control measured on screen (`measureInWindow`).
  Rect? Function(FflOrigin origin)? measure;

  // MARK: entering animations

  final since = <String, double>{};
  double _busyUntil = 0;
  Map<String, FflChip> chipTarget = {}, _chipFrom = {};
  double chipHeight = 40, _chipSince = -10;
  Object? _chipInputs;
  bool _generatedBefore = false, _libraryMountedBefore = true;
  double bookCardHeight = 141;

  /// Bumped whenever something the widget tree shows (not an animated number) changes.
  int revision = 0;
  Object? _shown;
  _Deps? _deps;

  static final _checkKeys = <String, String>{};
  static String checkKey(String topic) => _checkKeys[topic] ??= 'check:$topic';

  // MARK: - frame step

  /// Runs everything due up to [target] and applies the scripted scroll positions.
  void step(double target) {
    commit();
    advance(target);
    commit();
    applyAllScrolls();
  }

  /// Runs a touch-driven change at [now]: first everything that is due, then the change.
  void perform(double now, void Function() body) {
    if (frozen) return;
    advance(now);
    body();
    commit();
    applyAllScrolls();
  }

  int schedule(double delay, void Function() action) {
    final id = _nextId++;
    final item = _Scheduled(id, clock + (delay > 0 ? delay : 0), action);
    var index = _queue.length;
    while (index > 0 && _queue[index - 1].time > item.time) {
      index--;
    }
    _queue.insert(index, item);
    return id;
  }

  void cancel(int? id) {
    if (id != null) _queue.removeWhere((s) => s.id == id);
  }

  void advance(double target) {
    if (target < clock) return;
    while (_queue.isNotEmpty && _queue.first.time <= target) {
      final next = _queue.removeAt(0);
      if (next.time > clock) clock = next.time;
      next.action();
      commit();
    }
    clock = target;
  }

  /// Whether the clock has to keep running.
  bool get busy {
    if (frozen) return false;
    if (_queue.isNotEmpty || _shimmerRunning) return true;
    for (final m in _motions) {
      if (m != null) return true;
    }
    for (final d in directs) {
      if (d != null) return true;
    }
    if (clock < _busyUntil || clock < _chipSince + .3) return true;
    return !appProgress.done(clock) ||
        !detailProgress.done(clock) ||
        !headerCollapse.done(clock) ||
        !sheet.done(clock) ||
        !noticeFade.done(clock);
  }

  // MARK: - effects

  _Deps _currentDeps() => (
    _opening?.id,
    _generation?.id,
    _coverOperation?.id,
    _detailOperation?.id,
    detailReady,
    reduced,
    manual,
    autoPlay,
    foreground,
    notice,
    screen,
    topicsOpen,
    coverReady,
    generated,
    generating,
  );

  /// What React does after a render: every effect whose dependencies changed is cleaned up, then
  /// run again, in declaration order. An effect that sets state makes another pass.
  void commit() {
    for (var pass = 0; pass < 8; pass++) {
      final next = _currentDeps();
      final previous = _deps;
      if (previous == next) break;
      _deps = next;
      final first = previous == null;
      final old = previous ?? next;
      // Positional record fields, in the order of _currentDeps.
      final openingChanged = first || old.$1 != next.$1;
      final generationChanged = first || old.$2 != next.$2;
      final coverChanged = first || old.$3 != next.$3;
      final detailChanged = first || old.$4 != next.$4;
      final authorChanged = first || old.$5 != next.$5 || old.$6 != next.$6;
      final resumeChanged =
          first ||
          old.$7 != next.$7 ||
          old.$8 != next.$8 ||
          old.$9 != next.$9 ||
          old.$10 != next.$10 ||
          old.$6 != next.$6 ||
          old.$11 != next.$11 ||
          old.$12 != next.$12;
      final shimmerChanged =
          first ||
          old.$13 != next.$13 ||
          old.$9 != next.$9 ||
          old.$14 != next.$14 ||
          old.$15 != next.$15 ||
          old.$6 != next.$6 ||
          old.$11 != next.$11;
      final sheetChanged = first || old.$12 != next.$12;
      final noticeChanged = first || (old.$10 == null) != (next.$10 == null);
      final autoplayChanged =
          first ||
          old.$8 != next.$8 ||
          old.$7 != next.$7 ||
          old.$6 != next.$6 ||
          old.$9 != next.$9 ||
          old.$10 != next.$10;

      // Cleanups.
      if (openingChanged) _openingTimer = _cancel(_openingTimer);
      if (generationChanged) _generationTimer = _cancel(_generationTimer);
      if (coverChanged) _coverTimer = _cancel(_coverTimer);
      if (authorChanged) _authorTimer = _cancel(_authorTimer);
      if (detailChanged) _detailTimer = _cancel(_detailTimer);
      if (resumeChanged) _resumeTimer = _cancel(_resumeTimer);
      if (shimmerChanged) {
        final current = shimmerValue(clock);
        _shimmerRunning = false;
        _shimmerFrozen = current;
      }
      if (autoplayChanged) {
        cancelScript();
        headerCollapse.freeze(clock);
      }

      // Effects.
      final opening = _opening;
      if (openingChanged && opening != null) {
        _openingTimer = schedule(opening.deadline - clock, () {
          _openingTimer = null;
          _finishOpening(opening);
        });
      }
      final generation = _generation;
      if (generationChanged && generation != null) {
        _generationTimer = schedule(generation.deadline - clock, () {
          _generationTimer = null;
          _finishGeneration(generation);
        });
      }
      final cover = _coverOperation;
      if (coverChanged && cover != null) {
        _coverTimer = schedule(cover.deadline - clock, () {
          _coverTimer = null;
          _coverOperation = null;
          coverReady = true;
        });
      }
      if (authorChanged) {
        final ready = detailReady;
        _authorTimer = schedule(ready && !reduced ? 4.4 : 0, () {
          _authorTimer = null;
          authorReady = ready;
        });
      }
      final detail = _detailOperation;
      if (detailChanged && detail != null) {
        _detailTimer = schedule(detail.deadline - clock, () {
          _detailTimer = null;
          _detailOperation = null;
          detailReady = true;
        });
      }
      if (resumeChanged && manual) queueResume();
      if (shimmerChanged) {
        final active =
            !reduced &&
            foreground &&
            (generating ||
                screen == FflScreen.loading ||
                (generated && !coverReady));
        if (active) {
          _shimmerRunning = true;
          _shimmerFrom = _shimmerFrozen;
          _shimmerStart = clock;
        } else {
          _shimmerFrozen = 0;
        }
      }
      if (sheetChanged) {
        sheet.animate(
          topicsOpen ? 1 : 0,
          reduced ? .3 : .4,
          reduced ? FflCurve.linear : FflCurve.modal,
          clock,
        );
      }
      if (noticeChanged) {
        noticeFade.animate(notice == null ? 0 : 1, .3, FflCurve.linear, clock);
      }
      if (autoplayChanged &&
          autoPlay &&
          !manual &&
          !reduced &&
          foreground &&
          notice == null &&
          !userOwned) {
        cycle(clock);
      }
    }
    introHeight = metrics.introHeight(feature);
    _syncMounts();
    _updateChipLayout();
    final shown = Object.hashAll([
      screen,
      generated,
      coverReady,
      detailReady,
      authorReady,
      Object.hashAll(selected),
      activeCategory,
      feature,
      addingTopic,
      customTopic,
      notice,
      saved,
      bookmarked,
      selectedBook,
      topicsOpen,
      generating,
      topicInputActive,
      topicsMounted(clock),
      noticeMounted,
      introHeight,
    ]);
    if (shown != _shown) {
      _shown = shown;
      revision++;
    }
  }

  int? _cancel(int? id) {
    cancel(id);
    return null;
  }

  // MARK: - shimmer and derived state

  double shimmerValue(double time) {
    if (!_shimmerRunning) return _shimmerFrozen;
    final cycles = (time - _shimmerStart > 0 ? time - _shimmerStart : 0) / .9;
    final fraction = cycles - cycles.floorToDouble();
    return _shimmerFrom + (1 - _shimmerFrom) * fraction;
  }

  String? get statusText {
    if (generating || (generated && !coverReady)) return 'Creating content';
    if (screen == FflScreen.detail && !authorReady) {
      return detailReady ? 'Searching images' : 'Creating content';
    }
    return null;
  }

  List<String> get topicList => selected.isEmpty
      ? FflData.topics
      : const [...FflData.topics, ...FflData.moreTopics];

  /// `[...topicList, ...selected.filter(item => !topicList.includes(item))]`.
  List<String> get topicItems {
    final list = topicList;
    return [...list, ...selected.where((s) => !list.contains(s))];
  }

  bool get libraryVisible =>
      screen == FflScreen.library && !topicsOpen && notice == null;
  bool get detailVisible =>
      screen == FflScreen.detail && !topicsOpen && notice == null;
  bool get exploreVisible => screen == FflScreen.explore && notice == null;
  bool get bookmarked => bookmarks.contains(selectedBook);

  bool topicsMounted(double time) => topicsOpen || sheet.value(time) > .0001;
  bool get noticeMounted => notice != null || noticeFade.value(clock) > .0001;

  /// The loading lens' progress.
  double loaderProgress(double time) {
    final operation = _opening;
    if (operation == null) return reduced ? 1 : loaderLast;
    if (reduced) return 1;
    return clamp01((time - operation.startedAt) / operation.duration);
  }

  // MARK: - mount times

  void _mark(String key, bool on) {
    if (on) {
      if (since[key] == null) {
        since[key] = clock;
        if (clock + 3 > _busyUntil) _busyUntil = clock + 3;
      }
    } else {
      since.remove(key);
    }
  }

  void _syncMounts() {
    final libraryMounted = screen != FflScreen.loading;
    if (generated &&
        !_generatedBefore &&
        libraryMounted &&
        _libraryMountedBefore) {
      since['bookShift'] = clock;
      bookCardHeight = metrics.bookCardHeight();
      if (clock + 1 > _busyUntil) _busyUntil = clock + 1;
    }
    if (!generated) since.remove('bookShift');
    _generatedBefore = generated;
    _libraryMountedBefore = libraryMounted;
    _mark('status', libraryMounted && statusText != null);
    _mark('book', libraryMounted && generated);
    _mark('cover', libraryMounted && generated && coverReady);
    _mark('detailText', detailReady);
    _mark('author', (detailReady || reduced) && authorReady);
    _mark('heart', bookmarked);
    final sheetMounted = topicsMounted(clock);
    _mark('more', sheetMounted && selected.isNotEmpty);
    since.removeWhere(
      (key, _) =>
          key.startsWith('check:') &&
          (!sheetMounted || !selected.contains(key.substring(6))),
    );
    if (sheetMounted) {
      for (final topic in selected) {
        _mark(checkKey(topic), true);
      }
    }
  }

  /// 0 to 1: how far an `entering` animation has come.
  double entering(
    String key,
    double duration, {
    double delay = 0,
    FflCurve curve = FflCurve.inOutQuad,
  }) {
    if (reduced) return 1;
    final start = since[key];
    if (start == null) return 1;
    return curve.value((clock - start - delay) / duration);
  }

  /// The same for `ZoomIn.springify()`.
  double zoom(String key, FflSpring spring) {
    if (reduced) return 1;
    final start = since[key];
    if (start == null) return 1;
    return spring.value(clock - start);
  }

  // MARK: - chips (the topic sheet's wrapping row and its layout transition)

  Map<String, FflChip> _computeChips() {
    final containerWidth = width - 36;
    final scale = factor();
    final size = 15 * scale;
    final frames = <String, FflChip>{};
    var x = 0.0, y = 0.0;
    void place(String key, double w) {
      if (x > 0 && x + w > containerWidth + .01) {
        x = 0;
        y += 50;
      }
      frames[key] = FflChip(x, y, w);
      x += w + 10;
    }

    for (final topic in topicItems) {
      var w = 30 + metrics.textWidth(topic, size, FontWeight.w500);
      if (selected.contains(topic)) w += 6 + 17 * scale;
      place(topic, w);
    }
    if (addingTopic) {
      final sample = customTopic.isEmpty ? 'Your topic' : customTopic;
      final w = metrics.textWidth(sample, size, FontWeight.w400) + 33;
      place(chipKeyAdd, w > 140 ? w : 140);
    } else {
      place(
        chipKeyAdd,
        3 +
            30 +
            17 * scale +
            6 +
            metrics.textWidth('Add yours', size, FontWeight.w500),
      );
    }
    chipHeight = y + 40;
    return frames;
  }

  /// A chip's frame part-way along its layout transition, written into [out].
  bool chipFrame(String key, FflChip out) {
    final target = chipTarget[key];
    if (target == null) return false;
    final from = _chipFrom[key];
    if (reduced || from == null) {
      out
        ..x = target.x
        ..y = target.y
        ..width = target.width;
      return true;
    }
    final p = FflCurve.out.value((clock - _chipSince) / .24);
    out
      ..x = lerp(from.x, target.x, p)
      ..y = lerp(from.y, target.y, p)
      ..width = lerp(from.width, target.width, p);
    return true;
  }

  void _updateChipLayout() {
    if (!topicsMounted(clock)) {
      chipTarget = {};
      _chipFrom = {};
      _chipInputs = null;
      return;
    }
    final inputs = Object.hashAll([
      Object.hashAll(topicItems),
      Object.hashAll(selected),
      addingTopic,
      customTopic,
      width,
      typeScale,
      reduced,
    ]);
    if (inputs == _chipInputs) return;
    _chipInputs = inputs;
    final next = _computeChips();
    final origin = <String, FflChip>{};
    for (final key in next.keys) {
      final current = FflChip(0, 0, 0);
      if (chipFrame(key, current)) origin[key] = current;
    }
    _chipFrom = origin;
    chipTarget = next;
    _chipSince = clock;
  }

  // MARK: - scrolling

  bool isHorizontal(FflScroller id) =>
      id == FflScroller.carousel || id == FflScroller.categories;

  double currentOffset(FflScroller id) {
    final motion = _motions[id.index];
    if (motion != null) return motion.value(clock, limits[id.index]);
    return offsets[id.index];
  }

  /// `ScrollView.scrollTo` of the guided loop: 0.4 s on UIKit's ease in-out, clamped to the content.
  void scrollTo(FflScroller id, double value, {required bool animated}) {
    final from = currentOffset(id);
    _motions[id.index] = _ScrollMotion(from, value, clock, animated ? .4 : 0);
    _applyScroll(id);
  }

  /// `scrollTo` / `scrollToEnd` from a handler: the system scrolls the view itself.
  void scrollDirect(
    FflScroller id,
    double y, {
    bool toEnd = false,
    required bool animated,
  }) {
    _motions[id.index] = null;
    directs[id.index] = FflDirect(y, toEnd, animated);
  }

  void _applyScroll(FflScroller id) {
    final motion = _motions[id.index];
    if (motion == null) return;
    final limit = limits[id.index];
    offsets[id.index] = motion.value(clock, limit);
    dirty[id.index] = true;
    if (limit != null && motion.done(clock)) _motions[id.index] = null;
  }

  void applyAllScrolls() {
    for (final id in FflScroller.values) {
      _applyScroll(id);
    }
  }

  /// A finger took a scroll view the loop does not hand over on drags: its scripted scroll stops.
  void takeScroll(FflScroller id) {
    _motions[id.index] = null;
    directs[id.index] = null;
  }

  /// A finger moved a scroll view to [offset].
  void userScrolled(FflScroller id, double offset) {
    offsets[id.index] = offset;
    if (id == FflScroller.library) scrollY = offset;
  }

  // MARK: - handing the screen over

  /// `queueResume`: two quiet seconds after the last touch the loop starts again.
  void queueResume() {
    _resumeTimer = _cancel(_resumeTimer);
    final blocked =
        !autoPlay ||
        reduced ||
        !foreground ||
        notice != null ||
        topicsOpen ||
        screen != FflScreen.explore ||
        userOwned ||
        touching ||
        dragging.isNotEmpty;
    if (blocked) return;
    _resumeTimer = schedule(2, () {
      _resumeTimer = null;
      if (!userOwned && !touching && dragging.isEmpty) manual = false;
    });
  }

  /// `interrupt`: a person took over.
  void interrupt() {
    manual = true;
    _resumeTimer = _cancel(_resumeTimer);
    _headerTimer = _cancel(_headerTimer);
    headerCollapse.freeze(clock);
    if (screen != FflScreen.explore) userOwned = true;
    queueResume();
  }

  void touchBegan(double now) => perform(now, () {
    touching = true;
    interrupt();
  });

  void touchEnded(double now) => perform(now, () {
    touching = false;
    queueResume();
  });

  void scrollBegan(double now, FflScroller id) => perform(now, () {
    dragging.add(id);
    _motions[id.index] = null;
    directs[id.index] = null;
    interrupt();
  });

  void scrollEnded(double now, FflScroller id) => perform(now, () {
    dragging.remove(id);
    queueResume();
  });

  // MARK: - screens

  void moveTo(FflScreen next) {
    if (next != FflScreen.explore) _resumeTimer = _cancel(_resumeTimer);
    screen = next;
    if (reduced || !foreground) {
      appProgress.set(next == FflScreen.explore ? 0 : 1);
      detailProgress.set(next == FflScreen.detail ? 1 : 0);
    } else {
      appProgress.animate(
        next == FflScreen.explore ? 0 : 1,
        next == FflScreen.explore ? .22 : .28,
        FflCurve.out,
        clock,
      );
      detailProgress.animate(
        next == FflScreen.detail ? 1 : 0,
        .26,
        FflCurve.out,
        clock,
      );
    }
  }

  void _collapseHeader() {
    if (!foreground || touching || dragging.isNotEmpty) return;
    if (reduced) {
      headerCollapse.set(1);
    } else {
      headerCollapse.animate(1, 1, FflCurve.out, clock);
    }
  }

  void _beginOpening(double duration) {
    loaderLast = 0;
    _opening = _Opening(_nextOperation++, clock, duration);
    moveTo(FflScreen.loading);
  }

  void _clearOpening() {
    loaderLast = loaderProgress(clock);
    _opening = null;
  }

  void _finishOpening(_Opening operation) {
    _clearOpening();
    moveTo(FflScreen.library);
    _headerTimer = schedule(operation.deadline + 1 - clock, () {
      _headerTimer = null;
      _collapseHeader();
    });
  }

  void _beginDetail(FflBook book, double duration) {
    selectedBook = book;
    detailReady = false;
    _detailOperation = _Pending(_nextOperation++, clock + duration);
    scrollTo(FflScroller.detail, 0, animated: false);
    moveTo(FflScreen.detail);
  }

  void _beginGeneration(
    List<String> topics,
    double duration,
    double coverDelay,
    bool notifyHost,
  ) {
    generating = true;
    _generation = _Generation(
      _nextOperation++,
      clock + duration,
      topics,
      notifyHost,
      coverDelay,
    );
  }

  void _finishGeneration(_Generation operation) {
    _generation = null;
    generated = true;
    coverReady = false;
    generating = false;
    topicsOpen = false;
    _coverOperation = _Pending(
      _nextOperation++,
      operation.deadline + operation.coverDelay,
    );
    if (operation.notifyHost) {
      final callback = onBookCreated;
      final topics = List<String>.of(operation.topics);
      if (callback != null) scheduleMicrotask(() => callback(topics));
      if (!frozen) HapticFeedback.mediumImpact();
    }
  }

  /// The frame of a control in the block's coordinates (`captureOrigin`'s `measureInWindow`).
  /// The feature cards and the plus button sit where the layout puts them, so their frames
  /// follow from the scroll offsets; the recent list is measured on screen.
  Rect? frameFor(FflOrigin trigger, int index) {
    switch (trigger) {
      case FflOrigin.feature:
        final title = metrics.sectionTitleHeight(factor(1.7));
        final top =
            (insetTop - 14) +
            22 +
            title +
            14 -
            currentOffset(FflScroller.outer);
        final left =
            19 + index * (cardWidth + 14) - currentOffset(FflScroller.carousel);
        return Rect.fromLTWH(left, top, cardWidth, 330);
      case FflOrigin.plus:
        const rowHeight = 62.0;
        return Rect.fromLTWH(
          width - 20 - 56,
          height - (insetBottom - 14) - rowHeight + (rowHeight - 56) / 2,
          56,
          56,
        );
      case FflOrigin.recent:
        return measure?.call(trigger);
    }
  }

  void _captureOrigin(FflOrigin trigger, int index) {
    final found = frameFor(trigger, index);
    if (found != null && found.width > 0 && found.height > 0) {
      origin = found;
      originIsDefault = false;
    }
  }

  void configure({
    required double width,
    required double height,
    required double insetTop,
    required double insetBottom,
    required double typeScale,
    required bool reduced,
    required bool autoPlay,
    required double keyboardHeight,
  }) {
    this.width = width;
    this.height = height;
    this.insetTop = insetTop;
    this.insetBottom = insetBottom;
    this.typeScale = typeScale;
    this.reduced = reduced;
    this.autoPlay = autoPlay;
    this.keyboardHeight = keyboardHeight;
    if (originIsDefault) {
      origin = Rect.fromLTWH(16, insetTop + 78, cardWidth, 292);
    }
  }

  // MARK: - handlers of the controls

  void openFeature(double now, int index, [FflOrigin? trigger]) =>
      perform(now, () {
        interrupt();
        _clearOpening();
        _detailOperation = null;
        if (index != 0) {
          feature = index;
          notice = index == 1 ? FflData.placesNotice : FflData.portraitNotice;
          return;
        }
        returnOrigin = trigger ?? FflOrigin.feature;
        returnIndex = index;
        userOwned = true;
        _resumeTimer = _cancel(_resumeTimer);
        feature = index;
        scrollY = 0;
        headerCollapse.set(0);
        _captureOrigin(returnOrigin, index);
        _beginOpening(reduced ? .15 : .9);
        HapticFeedback.lightImpact();
      });

  void openDetail(double now, FflBook book) => perform(now, () {
    interrupt();
    _beginDetail(book, reduced ? .12 : .65);
  });

  void closeLibrary(double now) => perform(now, () {
    interrupt();
    _clearOpening();
    _detailOperation = null;
    _captureOrigin(returnOrigin, returnIndex);
    moveTo(FflScreen.explore);
  });

  void backToLibrary(double now) => perform(now, () {
    interrupt();
    _detailOperation = null;
    moveTo(FflScreen.library);
  });

  void toggleBookmark(double now) => perform(now, () {
    interrupt();
    if (bookmarks.contains(selectedBook)) {
      bookmarks = bookmarks.where((b) => b != selectedBook).toList();
    } else {
      bookmarks = [...bookmarks, selectedBook];
    }
    HapticFeedback.selectionClick();
  });

  void read(double now) => perform(now, () {
    interrupt();
    _detailOperation = null;
    detailReady = true;
    scrollDirect(FflScroller.detail, 560, animated: !reduced);
  });

  void generate(double now) => perform(now, () {
    if (selected.isEmpty || generating) return;
    FocusManager.instance.primaryFocus?.unfocus();
    topicInputActive = false;
    interrupt();
    _beginGeneration(
      List.of(selected),
      reduced ? .25 : 1.6,
      reduced ? .12 : .7,
      true,
    );
  });

  void closeTopics(double now) => perform(now, () {
    FocusManager.instance.primaryFocus?.unfocus();
    topicInputActive = false;
    interrupt();
    _generation = null;
    topicsOpen = false;
    generating = false;
  });

  void openTopics(double now) => perform(now, () {
    interrupt();
    topicsOpen = true;
  });

  void toggleSaved(double now) => perform(now, () {
    interrupt();
    saved = !saved;
  });

  void openNotice(double now, String text) => perform(now, () {
    interrupt();
    notice = text;
  });

  void closeNotice(double now) => perform(now, () => notice = null);

  void selectCategory(double now, String category) => perform(now, () {
    interrupt();
    activeCategory = category;
    HapticFeedback.selectionClick();
  });

  void scrollHome(double now) => perform(now, () {
    interrupt();
    scrollDirect(FflScroller.outer, 0, animated: !reduced);
  });

  void toggleTopic(double now, String topic) => perform(now, () {
    if (generating) return;
    interrupt();
    if (selected.contains(topic)) {
      selected = selected.where((s) => s != topic).toList();
    } else {
      selected = [...selected, topic];
    }
    HapticFeedback.selectionClick();
  });

  void beginAddingTopic(double now) => perform(now, () {
    if (generating) return;
    interrupt();
    addingTopic = true;
  });

  void addTopic(double now) => perform(now, () {
    final value = customTopic.trim();
    if (value.isNotEmpty && !selected.contains(value)) {
      selected = [...selected, value];
    }
    customTopic = '';
    addingTopic = false;
  });

  void setCustomTopic(double now, String text) => perform(now, () {
    customTopic = text.length > 32 ? text.substring(0, 32) : text;
  });

  void topicFieldFocused(double now) => perform(now, () {
    topicInputActive = true;
    interrupt();
    scrollDirect(FflScroller.topics, 0, toEnd: true, animated: !reduced);
  });

  void topicFieldBlurred(double now) => perform(now, () {
    topicInputActive = false;
    if (customTopic.trim().isEmpty) addingTopic = false;
  });

  // MARK: - the guided loop

  void _at(double base, double seconds, void Function() action) {
    _scriptTimers.add(schedule(base + seconds - clock, action));
  }

  void cancelScript() {
    for (final id in _scriptTimers) {
      cancel(id);
    }
    _scriptTimers.clear();
  }

  /// `cycle`: resets the screen and lays out the 39 s of timers.
  void cycle(double base) {
    returnOrigin = FflOrigin.feature;
    returnIndex = 0;
    _opening = null;
    _generation = null;
    _coverOperation = null;
    _detailOperation = null;
    screen = FflScreen.explore;
    feature = 0;
    generated = false;
    coverReady = false;
    selected = [];
    topicsOpen = false;
    generating = false;
    saved = false;
    bookmarks = [];
    selectedBook = FflBook.noticing;
    detailReady = false;
    appProgress.set(0);
    detailProgress.set(0);
    scrollY = 0;
    headerCollapse.set(0);
    scrollTo(FflScroller.outer, 0, animated: false);
    scrollTo(FflScroller.carousel, 0, animated: false);

    final step = cardWidth + 12;
    void scroll(FflScroller id, double to) => scrollTo(id, to, animated: true);
    _at(base, .5, () => scroll(FflScroller.carousel, step));
    _at(base, 1.5, () => scroll(FflScroller.carousel, step * 2));
    _at(base, 2.5, () => scroll(FflScroller.carousel, 0));
    _at(base, 3.5, () => scroll(FflScroller.outer, 240));
    _at(base, 5.5, () => scroll(FflScroller.outer, 480));
    _at(base, 6.6, () => scroll(FflScroller.outer, 900));
    _at(base, 8, () => scroll(FflScroller.outer, 0));
    _at(base, 9.75, () {
      _captureOrigin(FflOrigin.feature, 0);
      _beginOpening(2.75);
    });
    _at(base, 16, () => topicsOpen = true);
    _at(base, 17.25, () => selected = const ['Productivity']);
    _at(
      base,
      18.25,
      () => _beginGeneration(const ['Productivity'], 4.25, 1.5, false),
    );
    _at(base, 26.5, () => _beginDetail(FflBook.rituals, 2));
    // The reading pass: a short lift, a long read down to the author, back to the top.
    _at(base, 29.8, () => scroll(FflScroller.detail, 170));
    _at(base, 30.6, () => scroll(FflScroller.detail, 720));
    _at(base, 31.8, () => scroll(FflScroller.detail, 960));
    _at(base, 32.8, () => scroll(FflScroller.detail, double.infinity));
    _at(base, 33.8, () => scroll(FflScroller.detail, 170));
    _at(base, 34.6, () => scroll(FflScroller.detail, 0));
    _at(base, 35.5, () => moveTo(FflScreen.library));
    _at(base, 36.75, () {
      _captureOrigin(returnOrigin, returnIndex);
      moveTo(FflScreen.explore);
    });
    _at(base, loop, () => cycle(base + loop));
  }
}
