import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'engine.dart';
import 'frame.dart';
import 'motion.dart';
import 'parts.dart';
import 'screens.dart';

export 'parts.dart' show FolioFeatureLibraryResources;

/// Folio Feature Library: a light app-library home for invented apps. Explore holds a Featured
/// carousel of glass-orb cards, an Invites card, Popular apps with category chips and a Recently
/// added list, under a frosted Home and Explore pill with a plus button. Opening a feature fills
/// the screen through a loading lens into a library (a header card with Remix and Get, a book list
/// and Generate New); Generate New opens a topic sheet whose first pick suggests more topics, then
/// a new book is created and opens into a readable detail with sections and its author.
///
/// autoPlay (loop = 39 s): the carousel turns at 0.5, 1.5 and 2.5 s, the page scrolls down 3.5 to
/// 6.6 s and back at 8 s, the first card opens at 9.75 s from its own frame (280 ms) through a
/// neutral lens that turns into the green book orb, the library appears at 12.5 s and its header
/// card contracts into the toolbar orb 13.5 to 14.5 s. Topics open at 16 s, Productivity is picked
/// at 17.25 s, creation runs 18.25 to 22.5 s with a status pill, the cover arrives at 24 s and the
/// detail pushes in at 26.5 s (260 ms); its sections fill from 28.5 s, the author portrait at
/// 32.9 s, and a reading pass scrolls down to the author and back 29.8 to 34.6 s before returning
/// to the library at 35.5 s and home at 36.75 s.
///
/// Touch: any touch takes over; two quiet seconds later (while still on Explore) the loop starts
/// again. Once a person has opened a library the loop stays stopped, so created books and
/// favourites are kept. Reduced motion: no loop, the screens change with fades.
///
/// Built like the Swift version: the component's state, effects and timers ([FflEngine]) run on a
/// clock the engine steps itself, so every frame is a function of the loop time and [previewTime]
/// freezes any frame. The screens are widget trees of the engine's state; the parts that move
/// every frame rebuild from one frame of numbers, and the scroll views are taken to exact offsets
/// from the engine's tick. Not here: the Swift build's three-intensity progressive edge blur is
/// approximated by stacked blur bands, and the topic field is a plain `EditableText`.
class FolioFeatureLibrary extends StatefulWidget {
  const FolioFeatureLibrary({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onBookCreated,
  });

  /// The length of the guided loop, in seconds.
  static const double loop = FflEngine.loop;

  /// Plays the guided loop by itself.
  final bool autoPlay;

  /// Holds the loop at this time, in seconds, and ignores touches.
  final double? previewTime;

  /// Called when a person has generated a book, with the topics they picked.
  final void Function(List<String> topics)? onBookCreated;

  @override
  State<FolioFeatureLibrary> createState() => FolioFeatureLibraryState();
}

class _Tick extends ChangeNotifier {
  void notify() => notifyListeners();
}

/// A controller whose first position starts where the engine has the view.
class _Controller extends ScrollController {
  _Controller(this._initial);
  final double Function() _initial;
  @override
  double get initialScrollOffset => _initial();
}

class _Metrics implements FflMetrics {
  double width = 393, insetTop = 62, scale = 1;

  double _ceil(double v) => (v * 3).ceilToDouble() / 3;

  @override
  double textWidth(String text, double size, FontWeight weight) =>
      _ceil(textPainter(text, fflText(size, 0x111111, weight: weight)).width);

  @override
  double sectionTitleHeight(double factor) => _ceil(
    textPainter(
      'Featured',
      fflText(22, 0x111111, weight: FontWeight.w600, factor: factor),
    ).height,
  );

  (int, double, double, double, double)? _introKey;
  double _intro = 310;

  @override
  double introHeight(int feature) {
    final key = (feature, width, insetTop, scale, 0.0);
    if (key == _introKey) return _intro;
    _introKey = key;
    final f = FflData.features[feature];
    final inner = width - 20 - 36;
    final title = textPainter(
      f.name,
      fflText(20, 0, weight: FontWeight.w600, tracking: -.3, factor: scale),
      width: inner,
      align: TextAlign.center,
    ).height;
    final body = textPainter(
      f.body,
      fflText(13.5, 0, lineHeight: 17, factor: scale),
      width: inner,
      align: TextAlign.center,
    ).height;
    return _intro =
        (insetTop + 76 + 30 + 18 + title + 8 + body + 60 + 48 + 8 + 4 + 8)
            .ceilToDouble();
  }

  @override
  double bookCardHeight() {
    final inner = width - 36 - 24 - 74 - 12;
    final book = FflData.rituals;
    final name = textPainter(
      book.title,
      fflText(16, 0, weight: FontWeight.w500, lineHeight: 20, factor: scale),
      width: inner,
    ).height;
    final meta = textPainter(book.author, fflText(13, 0, factor: scale)).height;
    final note = textPainter(
      book.blurb,
      fflText(13, 0, lineHeight: 16, factor: scale),
      width: inner,
      maxLines: 3,
    ).height;
    final text = 4 + name + 3 + meta + 10 + note;
    return 12 + (text > 105 ? text : 105) + 12 + 12;
  }
}

class FolioFeatureLibraryState extends State<FolioFeatureLibrary>
    with SingleTickerProviderStateMixin, EngineClock
    implements FflHost {
  final _metrics = _Metrics();
  @override
  late FflEngine engine;
  @override
  final frame = FflFrame();
  final _tick = _Tick();
  final _rootKey = GlobalKey();
  @override
  final recentKey = GlobalKey();
  @override
  final featureKeys = List.generate(4, (_) => GlobalKey());
  late final List<_Controller> _controllers;
  final _limits = List<double?>.filled(FflScroller.values.length, null);
  int _revision = -1, _pointers = 0;
  bool _applying = false, _settling = false;

  // The environment the engine is configured with.
  double _width = 393, _height = 852, _top = 62, _bottom = 34;
  double _scale = 1, _keyboard = 0;
  bool _reduced = false;

  @override
  Listenable get tick => _tick;
  @override
  double get clockNow => now;
  @override
  double get typeScale => _scale;
  @override
  ScrollController controller(FflScroller id) => _controllers[id.index];

  bool get _previewing => widget.previewTime != null;

  @override
  bool get moving => !_previewing && engine.busy;

  @override
  void initState() {
    super.initState();
    _controllers = [
      for (final id in FflScroller.values)
        _Controller(() {
          final v = engine.offsets[id.index];
          return v.isFinite && v < 5e4 ? v : 0;
        }),
    ];
    for (final id in FflScroller.values) {
      final c = _controllers[id.index];
      c.addListener(() {
        if (_applying || !c.hasClients || _previewing) return;
        engine.userScrolled(id, c.position.pixels);
        if (id == FflScroller.library) {
          frame.update(engine);
          _tick.notify();
        }
      });
    }
    engine = _newEngine();
    if (!FolioFeatureLibraryResources.ready) {
      FolioFeatureLibraryResources.load().then(
        (_) {
          if (!mounted) return;
          setState(() {});
          _tick.notify();
        },
        onError: (Object error, StackTrace stack) => FlutterError.reportError(
          FlutterErrorDetails(exception: error, stack: stack),
        ),
      );
    }
  }

  FflEngine _newEngine() {
    final e = FflEngine(_metrics)
      ..frozen = _previewing
      ..onBookCreated = widget.onBookCreated
      ..measure = _measure;
    for (var i = 0; i < _limits.length; i++) {
      e.limits[i] = _limits[i];
    }
    _configure(e);
    return e;
  }

  void _configure(FflEngine e) {
    _metrics
      ..width = _width
      ..insetTop = _top
      ..scale = _scale;
    e.configure(
      width: _width,
      height: _height,
      insetTop: _top,
      insetBottom: _bottom,
      typeScale: _scale,
      reduced: _reduced,
      autoPlay: widget.autoPlay,
      keyboardHeight: _keyboard,
    );
  }

  /// A fresh engine played from zero to the preview time.
  void _replay() {
    engine = _newEngine();
    engine.step(widget.previewTime! < 0 ? 0 : widget.previewTime!);
    for (var i = 0; i < engine.dirty.length; i++) {
      engine.dirty[i] = true;
    }
    frame.update(engine);
    _revision = engine.revision;
  }

  Rect? _measure(FflOrigin origin) {
    final root = _rootKey.currentContext?.findRenderObject() as RenderBox?;
    final box = recentKey.currentContext?.findRenderObject() as RenderBox?;
    if (root == null || box == null || !box.attached) return null;
    return box.localToGlobal(Offset.zero, ancestor: root) & box.size;
  }

  @override
  void didChangeDependencies() {
    final mq = MediaQuery.of(context);
    final reduced = mq.disableAnimations;
    final scale = mq.textScaler.scale(1);
    final changed =
        _width != mq.size.width ||
        _height != mq.size.height ||
        _top != mq.padding.top ||
        _bottom != mq.padding.bottom ||
        _scale != scale ||
        _reduced != reduced ||
        _keyboard != mq.viewInsets.bottom ||
        _revision < 0;
    _width = mq.size.width;
    _height = mq.size.height;
    _top = mq.padding.top;
    _bottom = mq.padding.bottom;
    _scale = scale;
    _reduced = reduced;
    _keyboard = mq.viewInsets.bottom;
    if (changed) {
      if (_previewing) {
        _replay();
      } else {
        _configure(engine);
        engine.step(now);
        frame.update(engine);
        _revision = engine.revision;
      }
      _applyLater();
    }
    super.didChangeDependencies();
  }

  @override
  void didUpdateWidget(FolioFeatureLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    engine.onBookCreated = widget.onBookCreated;
    if (widget.previewTime != oldWidget.previewTime ||
        widget.autoPlay != oldWidget.autoPlay) {
      if (_previewing) {
        _replay();
      } else {
        if (oldWidget.previewTime != null) engine = _newEngine();
        _configure(engine);
        engine.step(now);
        frame.update(engine);
        _revision = engine.revision;
      }
      _applyLater();
      wake();
    }
  }

  /// Scroll offsets are written after the frame being built (a scroll view may not exist yet).
  void _applyLater() {
    if (_settling) return;
    _settling = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _settling = false;
      if (!mounted) return;
      if (_previewing) {
        // The content's extents are known now: replay with them if they were not.
        var learnt = false;
        for (final id in FflScroller.values) {
          final c = _controllers[id.index];
          if (!c.hasClients || !c.position.hasContentDimensions) continue;
          final max = c.position.maxScrollExtent;
          if (_limits[id.index] != max) {
            _limits[id.index] = max;
            learnt = true;
          }
        }
        if (learnt) _replay();
        for (var i = 0; i < engine.dirty.length; i++) {
          engine.dirty[i] = true;
        }
      }
      _sync();
    });
  }

  @override
  void onTick(double now, double dt) {
    _configure(engine);
    engine.step(now);
    _sync();
  }

  /// Hands the engine's state to the screens: scroll offsets, a rebuild when what is shown
  /// changed, and a new frame of numbers for the parts that move.
  void _sync() {
    final e = engine;
    for (final id in FflScroller.values) {
      final c = _controllers[id.index];
      if (!c.hasClients) continue;
      final p = c.position;
      if (!p.hasContentDimensions) continue;
      final max = p.maxScrollExtent;
      _limits[id.index] = max;
      e.limits[id.index] = max;
      final direct = e.directs[id.index];
      if (direct != null) {
        e.directs[id.index] = null;
        final target = direct.toEnd ? max : direct.target.clamp(0.0, max);
        if (direct.animated) {
          c.animateTo(
            target,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
          );
        } else {
          c.jumpTo(target);
        }
      } else if (e.dirty[id.index]) {
        e.dirty[id.index] = false;
        final want = e.offsets[id.index].clamp(0.0, max);
        if ((p.pixels - want).abs() > 1e-6) {
          _applying = true;
          c.jumpTo(want);
          _applying = false;
        }
      }
    }
    frame.update(e);
    if (e.revision != _revision) {
      _revision = e.revision;
      setState(() {});
    }
    _tick.notify();
  }

  @override
  void act(void Function(FflEngine e, double now) handler) {
    if (_previewing) return;
    handler(engine, now);
    _sync();
    wake();
  }

  @override
  Widget scrollable(FflScroller id, Widget child) =>
      NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.depth != 0 || _previewing) return false;
          final reports =
              id == FflScroller.outer ||
              id == FflScroller.carousel ||
              id == FflScroller.categories;
          if (n is ScrollStartNotification && n.dragDetails != null) {
            if (reports) {
              act((e, now) => e.scrollBegan(now, id));
            } else {
              engine.takeScroll(id);
            }
          } else if (n is ScrollEndNotification &&
              engine.dragging.contains(id)) {
            act((e, now) => e.scrollEnded(now, id));
          }
          return false;
        },
        child: child,
      );

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final e = engine;
    final inactive =
        e.screen == FflScreen.explore || e.topicsOpen || e.notice != null;
    final feature = FflData.features[e.feature];

    final surface = FflLive(
      host: this,
      builder: (f, child) {
        if (f.appOpacity <= .001) return const SizedBox.shrink();
        final m = Matrix4.translationValues(
          f.appTX + f.width / 2,
          f.appTY + f.height / 2,
          0,
        )..multiply(Matrix4.diagonal3Values(f.appSX, f.appSY, 1));
        m.multiply(Matrix4.translationValues(-f.width / 2, -f.height / 2, 0));
        return Opacity(
          opacity: clamp01(f.appOpacity),
          child: Transform(transform: m, child: child),
        );
      },
      child: IgnorePointer(
        ignoring: inactive,
        child: ClipRect(
          child: ColoredBox(
            color: rgb(0xF6F6F6),
            child: FflLive(
              host: this,
              builder: (f, child) =>
                  Opacity(opacity: clamp01(f.appContentOpacity), child: child),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: e.screen == FflScreen.loading
                        ? FflLoader(this)
                        : FflLibrary(this),
                  ),
                  Positioned.fill(child: FflDetail(this)),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    final bridge = FflLive(
      host: this,
      builder: (f, child) {
        if (f.bridgeOpacity <= .001) return const SizedBox.shrink();
        final o = e.origin;
        return Positioned(
          left: o.left + f.bridgeTX,
          top: o.top + f.bridgeTY,
          width: o.width,
          height: o.height,
          child: Opacity(
            opacity: clamp01(f.bridgeOpacity),
            child: Transform.scale(
              scale: f.bridgeScale,
              child: FflFeatureCard(
                item: feature,
                width: o.width,
                height: o.height,
                typeScale: _scale,
                clips: true,
              ),
            ),
          ),
        );
      },
    );

    final explore = IgnorePointer(
      ignoring: !e.exploreVisible,
      child: FflBlurEdges(
        enabled: e.exploreVisible,
        child: scrollable(
          FflScroller.outer,
          SingleChildScrollView(
            controller: controller(FflScroller.outer),
            physics: const FflScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            child: FflExplore(this),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      label: 'Folio feature library',
      hint: 'Browse featured apps, open a library, generate a book and read it',
      child: Listener(
        onPointerDown: (_) {
          _pointers++;
          act((e, now) => e.touchBegan(now));
        },
        onPointerUp: (_) => _lift(),
        onPointerCancel: (_) => _lift(),
        child: ClipRect(
          child: ColoredBox(
            color: rgb(0xEFEFEF),
            child: Stack(
              key: _rootKey,
              children: [
                Positioned.fill(child: explore),
                FflFloatingNav(this),
                Positioned.fill(child: surface),
                bridge,
                if (e.topicsMounted(e.clock))
                  Positioned.fill(child: FflTopicsSheet(this)),
                if (e.noticeMounted) Positioned.fill(child: FflNotice(this)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _lift() {
    _pointers = _pointers > 0 ? _pointers - 1 : 0;
    if (_pointers == 0) act((e, now) => e.touchEnded(now));
  }
}
