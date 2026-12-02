import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'driver.dart';
import 'icons.dart';
import 'motion.dart';
import 'particles.dart';
import 'resources.dart';
import 'text.dart';

export 'resources.dart' show HabitatSpecimenCarouselResources;

// Habitat Specimen Carousel: three flat cut-out Pokémon on a swipeable stage whose habitat is wiped
// across by a front. Tap a resting specimen for its signature move, hold to pet it, drag to change
// specimen. The Swift build draws the habitat, the creatures and the particles with Metal; this
// port follows the Kotlin twin, which runs the same shaders as runtime effects (one fragment shader
// each for the habitat, a creature, a move, the hearts and a mote) and the particle world on the CPU.

class _Type {
  const _Type(this.label, this.icon, this.color);
  final String label, icon;
  final int color;
}

class _Stage {
  const _Stage(this.name, this.number, [this.level]);
  final String name, number;
  final int? level;
}

class _Specimen {
  const _Specimen(
    this.name,
    this.number,
    this.species,
    this.weight,
    this.height,
    this.types,
    this.copy,
    this.stats,
    this.evolution,
  );
  final String name, number, species, weight, height, copy;
  final List<_Type> types;
  final List<int> stats;
  final List<_Stage> evolution;
}

const _specimens = <_Specimen>[
  _Specimen(
    'Charizard',
    '006',
    'Flame Pokémon',
    '90.5 kg',
    '1.7 m',
    [
      _Type('Fire', HscIcon.fire, 0xEAC28C),
      _Type('Flying', HscIcon.feather, 0xC2CBDD),
    ],
    'Charizard flies around the sky in search of powerful opponents. It breathes fire of such great heat that it '
        'melts anything. However, it never turns its fiery breath on any opponent weaker than itself.',
    [78, 84, 78, 109, 85, 100],
    [
      _Stage('Charmander', '004'),
      _Stage('Charmeleon', '005', 16),
      _Stage('Charizard', '006', 36),
    ],
  ),
  _Specimen(
    'Blastoise',
    '009',
    'Shellfish Pokémon',
    '85.5 kg',
    '1.6 m',
    [_Type('Water', HscIcon.water, 0x9CE0ED)],
    'Blastoise has water spouts that protrude from its shell. The water spouts are very accurate. They can shoot '
        'bullets of water with enough accuracy to strike empty cans from over 160 feet away.',
    [79, 83, 100, 85, 105, 78],
    [
      _Stage('Squirtle', '007'),
      _Stage('Wartortle', '008', 16),
      _Stage('Blastoise', '009', 36),
    ],
  ),
  _Specimen(
    'Bulbasaur',
    '001',
    'Seed Pokémon',
    '6.9 kg',
    '0.7 m',
    [
      _Type('Grass', HscIcon.leaf, 0xC2E9A2),
      _Type('Poison', HscIcon.bottleTonicSkull, 0xD2B4E6),
    ],
    'A strange seed was planted on its back at birth. The plant sprouts and grows with this Pokémon, soaking up '
        'sunlight to store energy for the long journey ahead.',
    [45, 49, 49, 65, 65, 45],
    [
      _Stage('Bulbasaur', '001'),
      _Stage('Ivysaur', '002', 16),
      _Stage('Venusaur', '003', 32),
    ],
  ),
];

const _tabs = ['About', 'Base stats', 'Evolution'];
const _statLabels = ['HP', 'Attack', 'Defense', 'Sp. Atk', 'Sp. Def', 'Speed'];
const _elementColors = [0xF2A766, 0x7FD3EA, 0xA9DD7F, 0xF2A766];
const _favoriteBurst = [0xF2A766, 0x7FD3EA, 0xA9DD7F];

/// Back light each habitat casts on the creature's silhouette (fire, water, grass).
const _rimLight = [
  [1.0, .55, .22],
  [.45, .85, 1.0],
  [.75, .95, .45],
];

/// Heart colours per habitat: ember, spray and petal.
const _hearts = [
  [1.0, .6, .42],
  [.62, .89, 1.0],
  [.78, .94, .56],
];

const _anchors = hscEmitters;
const _pressEase = Cubic(.23, 1, .32, 1);
const _swapEase = Cubic(.2, 0, 0, 1);
const _stripStride = 40.0, _stripThumb = 24.0, _stripSelected = 34.0;

/// The page's geometry in points (HabitatLayout and the Kotlin twin's layout block).
class HabitatSpecimenCarouselLayout {
  HabitatSpecimenCarouselLayout(Size size, EdgeInsets insets)
    : w = size.width,
      h = size.height,
      insetTop = insets.top,
      insetBottom = insets.bottom,
      s = size.width / 393 {
    heroTop = insetTop + 78 * s;
    heroHeight = math.max(
      190 * s,
      math.min(340 * s, h - insetTop - insetBottom - 415 * s),
    );
    creature = math.min(357 * s, heroHeight - 4 * s);
    gap = (w * .58).roundToDouble();
    identityTop = heroTop + heroHeight + 29 * s;
    tabsTop = identityTop + 60 * s + 48 * s;
    descriptionTop = tabsTop + 44 * s;
    factsTop = h - insetBottom - 84 * s;
    contentHeight = math.max(24.0, factsTop - descriptionTop - 4 * s);
    footerTop = h - insetBottom - 4 * s - _stripSelected;
    stage = HscLayout(
      width: w,
      height: heroTop + heroHeight + 40 * s,
      heroTop: heroTop,
      heroHeight: heroHeight,
      screenHeight: h,
      scale: s,
      size: creature,
      left: (w - creature) / 2,
      top: (heroHeight - creature) / 2,
      pad: (creature * hscCreaturePad).roundToDouble(),
    );
  }

  final double w, h, insetTop, insetBottom, s;
  late final double heroTop,
      heroHeight,
      creature,
      gap,
      identityTop,
      tabsTop,
      descriptionTop,
      factsTop;
  late final double contentHeight, footerTop;
  late final HscLayout stage;

  double get panelWidth => w - 54 * s;
  Rect get previousButton => Rect.fromLTWH(17 * s, insetTop + s, 48, 48);
  Rect get heartButton => Rect.fromLTWH(w - 17 * s - 48, insetTop + s, 48, 48);
  Rect get stageRect => Rect.fromLTWH(0, heroTop, w, heroHeight);
}

/// A swipeable Pokédex of three habitats, each with its specimen alive in it.
class HabitatSpecimenCarousel extends StatefulWidget {
  const HabitatSpecimenCarousel({
    super.key,
    this.autoPlay = true,
    this.previewTime,
  });

  final bool autoPlay;

  /// Freezes the loop at this time (seconds, taken modulo [hscLoop]).
  final double? previewTime;

  @override
  State<HabitatSpecimenCarousel> createState() =>
      _HabitatSpecimenCarouselState();
}

enum _Race { undecided, pan, hold, done }

class _HabitatSpecimenCarouselState extends State<HabitatSpecimenCarousel>
    with SingleTickerProviderStateMixin, EngineClock {
  late final driver = HscDriver(
    autoPlay: widget.autoPlay,
    gap: 228,
    width: 393,
  );
  final world = HscParticleWorld();
  final _frame = ValueNotifier(0);
  late final _painter = _Painter(this);
  HabitatSpecimenCarouselLayout? layout;

  /// Seconds on the frame clock (live) or the loop time (frozen); event times are on it.
  double clock = 0;
  int shownIndex = 0, nameFrom = 0;
  double nameAt = -1e9;
  int tab = 0, tabFrom = 0;
  double tabAt = -1e9;
  (int, int)? _picked;
  final favorites = [false, false, false];
  final favoriteAt = [-1e9, -1e9, -1e9];
  double _hapticAt = -1, _worldBase = -1;
  double? firstTouch;
  bool _wasRunning = false;

  int? _pointer;
  Object? _target;
  Offset _start = Offset.zero;
  double _downAt = 0;
  _Race _race = _Race.done;
  VelocityTracker? _tracker;

  bool get previewing => widget.previewTime != null;
  bool get particlesRun =>
      !previewing && !reducedMotion && HabitatSpecimenCarouselResources.ready;

  @override
  void initState() {
    super.initState();
    if (!HabitatSpecimenCarouselResources.ready) {
      HabitatSpecimenCarouselResources.load().then((_) {
        if (mounted) _frame.value++;
      });
    }
    driver
      ..onSignature = () {
        HapticFeedback.lightImpact();
        _hapticAt = clock + .215;
      }
      ..onLand = HapticFeedback.selectionClick
      ..onPet = HapticFeedback.lightImpact;
    _configure();
    PaintingBinding.instance.systemFonts.addListener(_fontsChanged);
  }

  // A font that arrives later changes every measure: the headlines are laid out again.
  void _fontsChanged() {
    final l = layout;
    if (l != null) _painter.fontsDirty = true;
    _frame.value++;
  }

  void _configure() {
    driver
      ..autoPlay = widget.autoPlay && !reducedMotion
      ..applyReduced(reducedMotion);
    final t = widget.previewTime;
    if (t != null) {
      driver.freeze(t);
      clock = t % hscLoop;
      final name = _Timeline.nameChange(clock);
      nameFrom = name.$1;
      shownIndex = name.$2;
      nameAt = name.$3;
      final tabs = _Timeline.tabChange(clock);
      tabFrom = tabs.$1;
      tab = tabs.$2;
      tabAt = tabs.$3;
    } else {
      shownIndex = driver.selectedIndex;
      tab = driver.autoTab;
    }
  }

  @override
  void didUpdateWidget(HabitatSpecimenCarousel old) {
    super.didUpdateWidget(old);
    if (old.autoPlay != widget.autoPlay ||
        old.previewTime != widget.previewTime) {
      if (old.previewTime != null && widget.previewTime == null) driver.reset();
      _configure();
      wake();
      _frame.value++;
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    if (reduced && !previewing) driver.reset();
    _configure();
    _frame.value++;
  }

  @override
  bool get moving =>
      !previewing &&
      (driver.autoPlay ||
          driver.settling ||
          _pointer != null ||
          clock < _busyUntil ||
          particlesRun && _wasRunning);

  double get _busyUntil => [
    nameAt + 1.6,
    tabAt + 1.0,
    favoriteAt.reduce(math.max) + .6,
    _hapticAt,
    firstTouch != null ? 0.0 : 6.1,
  ].reduce(math.max);

  @override
  void onTick(double now, double dt) {
    if (previewing) return;
    clock = now;
    final l = layout;
    if (l != null) {
      driver
        ..gap = l.gap
        ..width = l.w;
    }
    driver.frame(now * 1000, dt * 1000);
    _raceTimer();
    if (_hapticAt >= 0 && clock >= _hapticAt) {
      _hapticAt = -1;
      HapticFeedback.mediumImpact();
    }
    _events();
    final run = particlesRun && l != null;
    if (run) {
      if (!_wasRunning) {
        world.reset();
        _worldBase = now;
      }
      _painter.stepWorld(l, dt * 1000, (now - _worldBase) * 1000);
    }
    _wasRunning = run;
    _frame.value++;
  }

  void _events() {
    if (driver.selectedIndex != shownIndex) {
      nameFrom = shownIndex;
      shownIndex = driver.selectedIndex;
      nameAt = clock;
      setState(() {});
    }
    final picked = _picked;
    final next = picked != null && picked.$2 == driver.autoTab
        ? picked.$1
        : driver.autoTab;
    if (next != tab) {
      tabFrom = tab;
      tab = next;
      tabAt = clock;
    }
  }

  @override
  void dispose() {
    PaintingBinding.instance.systemFonts.removeListener(_fontsChanged);
    _frame.dispose();
    super.dispose();
  }

  // ---- Touch: buttons, tabs and thumbnails take a tap; the stage races a pan, a hold and a tap ----

  Object? _hit(Offset p) {
    final l = layout!;
    if (l.previousButton.contains(p)) return 'previous';
    if (l.heartButton.contains(p)) return 'heart';
    final tabs = _painter.tabRects(l);
    for (var i = 0; i < tabs.length; i++) {
      if (tabs[i].inflate(8).contains(p)) return ('tab', i);
    }
    final cx = l.w / 2, cy = l.footerTop + _stripSelected / 2;
    for (var i = 0; i < 3; i++) {
      final x = cx + hscDistance(i, driver.position) * _stripStride;
      if ((Offset(x, cy) - p).distance < 22) return ('thumb', i);
    }
    if (l.stageRect.contains(p)) return 'stage';
    return null;
  }

  void _down(PointerDownEvent e) {
    if (previewing || layout == null || _pointer != null) return;
    final target = _hit(e.localPosition);
    if (target == null) return;
    _pointer = e.pointer;
    _target = target;
    firstTouch ??= clock;
    _start = _lastPoint = e.localPosition;
    _downAt = clock;
    if (target == 'stage') {
      final l = layout!;
      _tracker = VelocityTracker.withKind(e.kind)
        ..addPosition(e.timeStamp, e.localPosition);
      _race = _Race.undecided;
      driver.touchDown(_start.dx, _start.dy - l.heroTop);
    }
    wake();
  }

  void _raceTimer() {
    if (_pointer == null || _target != 'stage' || _race != _Race.undecided)
      return;
    if (clock - _downAt < .38) return;
    if ((_lastPoint - _start).distance <= 12) {
      _race = _Race.hold;
      driver
        ..holdStart()
        ..panFinalize()
        ..tapFinalize();
    } else {
      _race = _Race.done;
    }
  }

  Offset _lastPoint = Offset.zero;

  void _move(PointerMoveEvent e) {
    if (e.pointer != _pointer || _target != 'stage') return;
    final l = layout!;
    final p = e.localPosition;
    _lastPoint = p;
    _tracker?.addPosition(e.timeStamp, p);
    driver.touchMove(p.dx, p.dy - l.heroTop);
    final distance = (p - _start).distance;
    double vx() => _tracker?.getVelocity().pixelsPerSecond.dx ?? 0;
    switch (_race) {
      case _Race.undecided:
        if (distance >= 3) {
          _race = _Race.pan;
          driver
            ..tapFinalize()
            ..panUpdate(p.dx - _start.dx, vx(), p.dx);
        }
      case _Race.pan:
        driver.panUpdate(p.dx - _start.dx, vx(), p.dx);
      case _Race.hold:
        if (distance > 12) {
          _race = _Race.done;
          driver.holdFinalize();
        }
      case _Race.done:
        break;
    }
    _frame.value++;
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    final up = e is PointerUpEvent;
    final p = e.localPosition;
    final target = _target;
    _target = null;
    if (target == 'stage') {
      final l = layout!;
      final elapsed = clock - _downAt;
      final distance = (p - _start).distance;
      switch (_race) {
        case _Race.undecided:
          if (up && elapsed <= .45 && distance <= 10)
            driver.tapEnd(p.dx, p.dy - l.heroTop);
          driver
            ..panFinalize()
            ..tapFinalize();
        case _Race.pan:
          if (up)
            driver.panEnd(_tracker?.getVelocity().pixelsPerSecond.dx ?? 0);
          driver.panFinalize();
        case _Race.hold:
          driver.holdFinalize();
        case _Race.done:
          break;
      }
      driver.touchUp();
      _race = _Race.done;
    } else if (up && (p - _start).distance < 12 && _hit(p) == target) {
      _press(target);
    }
    wake();
    _frame.value++;
  }

  void _press(Object? target) {
    final index = driver.selectedIndex;
    if (target == 'previous') {
      driver.select((index + 2) % 3);
    } else if (target == 'heart') {
      if (!favorites[index]) HapticFeedback.lightImpact();
      favorites[index] = !favorites[index];
      favoriteAt[index] = clock;
      setState(() {});
    } else if (target case ('tab', final int i)) {
      driver.hold(6000);
      _picked = (i, driver.autoTab);
    } else if (target case ('thumb', final int i)) {
      driver.select(i);
    }
  }

  void _step(int delta) {
    if (previewing) return;
    driver.select((driver.selectedIndex + delta + 3) % 3);
    wake();
  }

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        final current = layout;
        if (current == null ||
            current.w != size.width ||
            current.h != size.height ||
            current.insetTop != padding.top) {
          layout = HabitatSpecimenCarouselLayout(size, padding);
          _painter.layoutChanged(layout!);
        }
        final l = layout!;
        final specimen = _specimens[shownIndex];
        final favorite = favorites[shownIndex];
        return Listener(
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: Semantics(
                  label: 'Pokédex carousel, ${specimen.name}',
                  hint:
                      'Swipe horizontally to choose a Pokémon. Tap to see its signature move, or touch and hold '
                      'to pet it',
                  customSemanticsActions: {
                    const CustomSemanticsAction(label: 'Next Pokémon'): () =>
                        _step(1),
                    const CustomSemanticsAction(
                      label: 'Previous Pokémon',
                    ): () =>
                        _step(-1),
                  },
                  child: CustomPaint(painter: _painter, size: size),
                ),
              ),
              Positioned.fromRect(
                rect: l.previousButton,
                child: Semantics(
                  button: true,
                  label: 'Previous Pokémon',
                  onTap: () => _step(-1),
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned.fromRect(
                rect: l.heartButton,
                child: Semantics(
                  button: true,
                  label:
                      '${favorite ? 'Remove' : 'Add'} ${specimen.name} ${favorite ? 'from' : 'to'} favorites',
                  onTap: () => _press('heart'),
                  child: const SizedBox.expand(),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Where the demo's text changes fall in the loop, for frozen frames: the last change before a time.
abstract final class _Timeline {
  static List<(double, int, int)>? _names, _tabsAt;

  static List<(double, int, int)> _scan(int Function(double p) of) {
    final out = <(double, int, int)>[];
    const n = 8100;
    var last = of(0);
    for (var i = 1; i <= n; i++) {
      final t = hscLoop * i / n;
      final v = of(i == n ? .9999999 : t / hscLoop);
      if (v != last) out.add((t, last, v));
      last = v;
    }
    return out;
  }

  static (int, int, double) _last(List<(double, int, int)> changes, double t) {
    (double, int, int)? found;
    for (final c in changes) {
      if (c.$1 <= t + 1e-9) found = c;
    }
    if (found != null) return (found.$2, found.$3, found.$1);
    final c = changes.last;
    return (c.$2, c.$3, c.$1 - hscLoop);
  }

  static (int, int, double) nameChange(double t) =>
      _last(_names ??= _scan((p) => hscNearest(hscTimelinePosition(p))), t);
  static (int, int, double) tabChange(double t) =>
      _last(_tabsAt ??= _scan(hscTimelineTab), t);
}

class _Painter extends CustomPainter {
  _Painter(this.state) : super(repaint: state._frame);

  final _HabitatSpecimenCarouselState state;
  HscDriver get d => state.driver;

  // Per-frame scratch, allocated once.
  final _exchange = [HscExchange(), HscExchange(), HscExchange()];
  final _pose = [HscPose(), HscPose(), HscPose()];
  final _place = [HscPlacement(), HscPlacement(), HscPlacement()];
  final _crossing = HscCrossing();
  final _point = Float64List(8);
  final _leaf = Float32List(48), _leafState = Float32List(48);
  final _paint = Paint();
  final _shaderPaint = Paint();
  ui.FragmentShader? _env, _creature, _signature, _affection, _mote;
  HscMorph? _species, _name, _ghost;
  double _scale = -1;
  bool fontsDirty = false;

  void layoutChanged(HabitatSpecimenCarouselLayout l, {bool force = false}) {
    if (l.s == _scale && !force) return;
    _scale = l.s;
    final s = l.s;
    _species = HscMorph(
      texts: [for (final x in _specimens) x.species],
      fontSize: 10 * s,
      tracking: s,
      width: l.w,
      height: 15 * s,
      color: 0xB3C1AD,
      weight: FontWeight.w400,
    );
    _name = HscMorph(
      texts: [for (final x in _specimens) x.name],
      fontSize: 37 * s,
      tracking: -1.3 * s,
      width: l.w,
      height: 45 * s,
      color: 0xF5F4E9,
      weight: FontWeight.w600,
    );
    _ghost = HscMorph(
      texts: [for (final x in _specimens) x.number],
      fontSize: 168 * s,
      tracking: -6 * s,
      width: l.w,
      height: (168 * s * 1.34).roundToDouble(),
      color: 0xC5DAC7,
      weight: FontWeight.w700,
      alpha: .065,
    );
  }

  bool get _reduced => d.reduced;
  double get _since => state.clock - state.nameAt;

  // ---- The creatures' state this frame ----

  void _creatureState(int index, HabitatSpecimenCarouselLayout l) {
    final exchange = _exchange[index]..set(index, d.position, _reduced);
    final performing = d.powerIndex == index;
    final pose = _pose[index]
      ..set(
        t: d.time,
        reduced: _reduced,
        role: exchange.role,
        f: exchange.f,
        press: d.press.value,
        look: d.look.value,
        pet: d.pet.value,
        petClock: d.petClock,
        land: !_reduced && d.landingIndex == index
            ? hscLandEnvelope(d.landing.value)
            : 0,
        signature: performing ? d.power.value : 0,
        fx: performing ? d.fx.value : -1,
        index: index,
      );
    final st = l.stage;
    _place[index].set(
      index: index,
      size: st.size,
      pad: st.pad,
      left: st.left,
      top: st.top,
      heroTop: st.heroTop,
      width: st.width,
      scale: st.scale,
      exchange: exchange,
      pose: pose,
    );
  }

  void _bodyPoint(int index, double x, double y, Float64List out, int at) =>
      hscBodyPoint(index, _place[index], _pose[index], _scale, x, y, out, at);

  void stepWorld(HabitatSpecimenCarouselLayout l, double dtMs, double nowMs) {
    final index = d.powerIndex;
    _creatureState(index, l);
    state.world.step(
      d,
      l.stage,
      dtMs,
      nowMs,
      (x, y, out, at) => _bodyPoint(index, x, y, out, at),
      _pose[index].flameGrow,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = state.layout;
    if (l == null) return;
    if (fontsDirty) {
      fontsDirty = false;
      layoutChanged(l, force: true);
    }
    canvas.drawRect(Offset.zero & size, _paint..color = rgb(0x111D19));
    final ready = HabitatSpecimenCarouselResources.ready;
    if (ready) {
      _env ??= HabitatSpecimenCarouselResources.environment!.fragmentShader();
      _creature ??= HabitatSpecimenCarouselResources.creature!.fragmentShader();
      _signature ??= HabitatSpecimenCarouselResources.signature!
          .fragmentShader();
      _affection ??= HabitatSpecimenCarouselResources.affection!
          .fragmentShader();
      _mote ??= HabitatSpecimenCarouselResources.mote!.fragmentShader();
      _environment(canvas, l);
      if (state.particlesRun && state._wasRunning) _particles(canvas, 0);
      _signatureLayer(canvas, l, 0);
    }
    _ghostText(canvas, l);
    if (ready) {
      for (var i = 0; i < 3; i++) {
        _creatureLayer(canvas, l, i);
      }
    }
    // z 10: eyebrow, identity, types, panels, facts, footer.
    _eyebrow(canvas, l);
    _identity(canvas, l);
    _types(canvas, l);
    _panels(canvas, l);
    _facts(canvas, l);
    _footer(canvas, l);
    _hint(canvas, l);
    _header(canvas, l);
    if (ready) {
      _affectionLayer(canvas, l);
      _signatureLayer(canvas, l, 1);
      if (state.particlesRun && state._wasRunning) _particles(canvas, 1);
    }
  }

  void _shaderRect(Canvas canvas, Rect rect, ui.FragmentShader shader) {
    _shaderPaint
      ..color = const Color(0xFFFFFFFF)
      ..shader = shader;
    canvas.drawRect(rect, _shaderPaint);
  }

  void _environment(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final sh = _env!;
    var liftX = 0.0, liftY = 0.0;
    if (!_reduced) {
      final p = d.position, f = p - p.floorToDouble(), from = p.floor() % 3;
      liftX = f > .0005 ? hscHopLift(f) * hscHopHeight * l.creature : 0;
      liftY = d.landingIndex == from
          ? math.max(0, hscLandEnvelope(d.landing.value))
          : 0;
    }
    var i = 0;
    for (final v in [
      l.w,
      l.h,
      l.heroTop,
      l.heroHeight,
      l.creature,
      hscExchangeDrift * l.w,
      (l.heroHeight - l.creature) / 2,
      d.position,
      d.time,
      _reduced ? 1.0 : 0.0,
      d.influence.value,
      hscSignatureEnvelope(d.power.value),
      d.powerIndex.toDouble(),
      liftX,
      liftY,
    ]) {
      sh.setFloat(i++, v);
    }
    _shaderRect(canvas, Rect.fromLTWH(0, 0, l.w, l.h), sh);
  }

  void _creatureLayer(
    Canvas canvas,
    HabitatSpecimenCarouselLayout l,
    int index,
  ) {
    _creatureState(index, l);
    final exchange = _exchange[index];
    if (exchange.role < 0) return;
    final pose = _pose[index], p = _place[index], rig = hscRigs[index];
    final st = l.stage, k = p.k, size = st.size;
    final sh = _creature!;
    var i = 0;
    void f4(double a, double b, double c, double e) {
      sh
        ..setFloat(i++, a)
        ..setFloat(i++, b)
        ..setFloat(i++, c)
        ..setFloat(i++, e);
    }

    final performing = d.powerIndex == index;
    final flame = rig.flame;
    f4(0, 0, size, size);
    f4(0, 0, size, size);
    f4(size, p.fy, .9, pose.headShift * st.scale);
    f4(
      p.c / pose.sx,
      p.s / pose.sx,
      p.fx - (p.c * p.ox + p.s * p.oy) / pose.sx,
      p.z,
    );
    f4(
      -p.s / pose.sy,
      p.c / pose.sy,
      p.fy - (-p.s * p.ox + p.c * p.oy) / pose.sy,
      exchange.f,
    );
    for (var j = 0; j < 4; j++) {
      final joint = rig.joints[j];
      f4(
        joint.pivot[0] * k,
        joint.pivot[1] * k,
        joint.center[0] * k,
        joint.center[1] * k,
      );
    }
    f4(
      rig.joints[0].radius * k,
      pose.angles[0],
      rig.joints[1].radius * k,
      pose.angles[1],
    );
    f4(
      rig.joints[2].radius * k,
      pose.angles[2],
      rig.joints[3].radius * k,
      pose.angles[3],
    );
    f4(rig.chest[0] * k, rig.chest[1] * k, rig.chest[2] * k, pose.breath);
    f4(rig.hips * k, pose.shift * k, pose.hang, 10 * k);
    for (final e in rig.eyes) {
      f4(e[0] * k, e[1] * k, e[2] * k, e[3] * k);
    }
    f4(pose.lid, pose.squint, p.originX, p.originY);
    f4(l.w, l.h, d.frontPhase, exchange.role == 1 ? 1 : 0);
    final tint = _rimLight[index];
    f4(
      tint[0],
      tint[1],
      tint[2],
      ((hscWrap(d.position).floor() + 1) % 3).toDouble(),
    );
    f4(d.light[0], d.light[1], d.light[2], .6);
    f4(
      rig.glowAt[0] * k,
      rig.glowAt[1] * k,
      rig.glowRadius * k,
      performing ? hscSignatureEnvelope(d.power.value) : 0,
    );
    f4(
      rig.glowColor[0],
      rig.glowColor[1],
      rig.glowColor[2],
      exchange.role == 0 ? .3 * exchange.f : 0,
    );
    f4(
      rig.faceAt[0] * k,
      rig.faceAt[1] * k,
      rig.faceRadius * k,
      pose.yaw * rig.faceShift * k,
    );
    if (flame != null) {
      f4(flame[0] * k, flame[1] * k, flame[2] * k, 1);
      f4(flame[3] * k, flame[4] * k, flame[5] * k, flame[6] * k);
    } else {
      f4(0, 0, 1, 0);
      f4(0, 0, 1, 1);
    }
    f4(pose.flameGrow, d.time * hscLoop, pose.flameStretch, _reduced ? 0 : 1);
    f4(0, 0, 0, 0);
    sh
      ..setImageSampler(
        0,
        HabitatSpecimenCarouselResources.arts[index],
        filterQuality: FilterQuality.low,
      )
      ..setImageSampler(
        1,
        HabitatSpecimenCarouselResources.normals[index],
        filterQuality: FilterQuality.low,
      );
    final view = size + st.pad * 2;
    canvas
      ..save()
      ..translate(p.originX, p.originY)
      ..scale(p.z);
    _shaderRect(canvas, Rect.fromLTWH(0, 0, view, view), sh);
    canvas.restore();
  }

  void _signatureLayer(
    Canvas canvas,
    HabitatSpecimenCarouselLayout l,
    int layer,
  ) {
    final secs = d.fx.value;
    final run = state.particlesRun && state._wasRunning;
    if (!(secs > 0 &&
        secs < hscFxS &&
        (layer == 1 || (d.powerIndex == 2 && !run))))
      return;
    final index = d.powerIndex;
    _creatureState(index, l);
    final st = l.stage, exchange = _exchange[index];
    final a = _anchors[index];
    final q = _point;
    _bodyPoint(index, a[0], a[1], q, 0);
    _bodyPoint(index, a[2], a[3], q, 2);
    _bodyPoint(index, a[0] + a[4] * 24, a[1] + a[5] * 24, q, 4);
    _bodyPoint(index, a[2] + a[6] * 24, a[3] + a[7] * 24, q, 6);
    final k = st.size / 512, unit = st.size / 344;
    final shift = exchange.drift * hscExchangeDrift * st.width;
    final emitAx = st.left + a[0] * k + shift,
        emitAy = st.heroTop + st.top + a[1] * k;
    final emitBx = st.left + a[2] * k + shift,
        emitBy = st.heroTop + st.top + a[3] * k;
    final floorY = st.heroTop + st.top + hscRigs[index].feet * k;
    if (index == 2 && !run) {
      hscLeafUniforms(secs, emitAx, emitAy, floorY, unit, _leaf, _leafState);
    } else {
      _leaf.fillRange(0, 48, 0);
      _leafState.fillRange(0, 48, 0);
    }
    final sh = _signature!;
    var i = 0;
    for (final v in [
      st.width,
      st.height,
      secs,
      index.toDouble(),
      layer.toDouble(),
      floorY,
      unit,
      st.heroTop * .55,
      q[0],
      q[1],
      q[2],
      q[3],
      q[4] - q[0],
      q[5] - q[1],
      q[6] - q[2],
      q[7] - q[3],
      emitAx,
      emitAy,
      emitBx,
      emitBy,
      st.width,
      st.screenHeight,
      exchange.f,
      d.frontPhase,
      exchange.role.toDouble(),
      ((hscWrap(d.position).floor() + 1) % 3).toDouble(),
      run ? 0.0 : 1.0,
      0.0,
    ]) {
      sh.setFloat(i++, v);
    }
    for (final v in _leaf) {
      sh.setFloat(i++, v);
    }
    for (final v in _leafState) {
      sh.setFloat(i++, v);
    }
    _shaderRect(canvas, Rect.fromLTWH(0, 0, st.width, st.height), sh);
  }

  void _affectionLayer(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final alive =
        d.pet.value > 0 || (d.petUntil >= 0 && d.petClock < d.petUntil + 1.4);
    if (!alive) return;
    final top = math.max(0.0, l.heroTop - 70),
        height = l.heroTop + l.heroHeight - top;
    final index = hscNearest(d.position);
    final head = hscRigs[index].joints[0].center, k = l.creature / 512;
    final color = _hearts[index];
    final sh = _affection!;
    var i = 0;
    for (final v in [
      l.w,
      height,
      (l.w - l.creature) / 2 + head[0] * k,
      l.heroTop - top + (l.heroHeight - l.creature) / 2 + head[1] * k,
      d.petClock,
      math.min(d.petUntil, 1e6),
      l.w / 393,
      color[0],
      color[1],
      color[2],
      _reduced ? 1.0 : 0.0,
    ]) {
      sh.setFloat(i++, v);
    }
    canvas
      ..save()
      ..translate(0, top);
    _shaderRect(canvas, Rect.fromLTWH(0, 0, l.w, height), sh);
    canvas.restore();
  }

  void _particles(Canvas canvas, int layer) {
    final l = state.layout!;
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(0, 0, l.w, l.stage.height));
    _shaderPaint
      ..color = const Color(0xFFFFFFFF)
      ..shader = _mote;
    state.world.draw(canvas, layer, _mote!, _shaderPaint);
    canvas.restore();
  }

  // ---- Text and chrome ----

  void _ghostText(Canvas canvas, HabitatSpecimenCarouselLayout l) =>
      _ghost!.paint(
        canvas,
        0,
        l.heroTop - 10 * l.s,
        state.nameFrom,
        state.shownIndex,
        _since,
        _reduced,
      );

  void _identity(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    _species!.paint(
      canvas,
      0,
      l.identityTop,
      state.nameFrom,
      state.shownIndex,
      _since,
      _reduced,
    );
    _name!.paint(
      canvas,
      0,
      l.identityTop + 15 * l.s,
      state.nameFrom,
      state.shownIndex,
      _since,
      _reduced,
    );
  }

  void _icon(
    Canvas canvas,
    String d,
    double left,
    double top,
    double size,
    int color, [
    double alpha = 1,
  ]) => paintHscIcon(
    canvas,
    d,
    left,
    top,
    size,
    _paint..color = rgb(color, alpha),
  );

  void _swap(Canvas canvas, Rect box, void Function(int index) draw) =>
      hscSwap(canvas, box, d.position, 3, _reduced, _crossing, draw);

  void _eyebrow(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s, top = l.insetTop + 58 * s, box = 17 * s;
    final label = hscText(
      'POKÉDEX',
      10 * s,
      0xD0D8C9,
      weight: FontWeight.w500,
      tracking: 3,
    );
    hscPaintCentred(canvas, label, 26 * s, top, box);
    final right = 26 * s + l.w - 53 * s;
    _swap(canvas, Rect.fromLTWH(right - 64 * s, top, 64 * s, box), (i) {
      final p = hscText(
        '#${_specimens[i].number}',
        12 * s,
        0xF1F4E7,
        weight: FontWeight.w600,
        tracking: 2,
        tabular: true,
      );
      hscPaintCentred(canvas, p, right, top, box, anchor: 1);
    });
  }

  void _types(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s, top = l.identityTop + 60 * s + 9 * s, row = 25 * s;
    _swap(canvas, Rect.fromLTWH(16, top, l.w - 32, row), (i) {
      final types = _specimens[i].types;
      final widths = <double>[];
      for (final t in types) {
        final label = hscText(
          t.label,
          10 * s,
          t.color,
          weight: FontWeight.w600,
        );
        widths.add(11 * s * 2 + 12 * s + 5 + label.width);
      }
      final total = widths.reduce((a, b) => a + b) + 8 * s * (types.length - 1);
      var x = (l.w - total) / 2;
      for (var j = 0; j < types.length; j++) {
        final t = types[j];
        final pill = RRect.fromRectAndRadius(
          Rect.fromLTWH(x, top, widths[j], row),
          Radius.circular(15 * s),
        );
        canvas
          ..drawRRect(pill, _paint..color = rgb(t.color, 8 / 255))
          ..drawRRect(
            pill.deflate(1 / 6),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1 / 3
              ..color = rgb(t.color, 0x45 / 255),
          );
        _icon(
          canvas,
          t.icon,
          x + 11 * s,
          top + (row - 12 * s) / 2,
          12 * s,
          t.color,
        );
        final label = hscText(
          t.label,
          10 * s,
          t.color,
          weight: FontWeight.w600,
        );
        hscPaintCentred(canvas, label, x + 11 * s + 12 * s + 5, top, row);
        x += widths[j] + 8 * s;
      }
    });
  }

  void _facts(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s,
        top = l.factsTop,
        left = 25 * s,
        width = l.w - 50 * s,
        line = 17 * s;
    canvas.drawRect(
      Rect.fromLTWH(left, top, width, 1 / 3),
      _paint..color = const Color(0x19D4E4DA),
    );
    final column = width / 2;
    canvas.drawRect(
      Rect.fromLTWH(left + column, top + 10 * s, 1 / 3, 34 * s),
      _paint..color = const Color(0x1AD4E4DA),
    );
    for (var c = 0; c < 2; c++) {
      final icon = c == 0 ? HscIcon.weightKilogram : HscIcon.ruler;
      final label = hscText(
        c == 0 ? 'WEIGHT' : 'HEIGHT',
        8 * s,
        0xA5B49D,
        tracking: 1,
      );
      var valueWidth = 58 * s;
      for (final sp in _specimens) {
        valueWidth = math.max(
          valueWidth,
          hscText(
            c == 0 ? sp.weight : sp.height,
            12 * s,
            0xEFF3E4,
            weight: FontWeight.w600,
            line: line,
          ).width,
        );
      }
      final rowWidth = 15 * s + 7 + valueWidth;
      final cx = left + column * c + column / 2;
      final rowTop = top + 10 * s;
      final x0 = cx - rowWidth / 2;
      _icon(canvas, icon, x0, rowTop + (line - 15 * s) / 2, 15 * s, 0xB1C1B0);
      _swap(canvas, Rect.fromLTWH(x0 + 15 * s + 7, rowTop, valueWidth, line), (
        i,
      ) {
        final sp = _specimens[i];
        final p = hscText(
          c == 0 ? sp.weight : sp.height,
          12 * s,
          0xEFF3E4,
          weight: FontWeight.w600,
          line: line,
        );
        p.paint(canvas, Offset(x0 + 15 * s + 7, rowTop));
      });
      label.paint(canvas, Offset(cx - label.width / 2, rowTop + line + 5));
    }
  }

  void _footer(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s,
        top = l.footerTop,
        left = 27 * s,
        width = l.w - 54 * s,
        h = _stripSelected;
    _icon(
      canvas,
      HscIcon.pokeball,
      left,
      top + (h - 14 * s) / 2,
      14 * s,
      0xA9B8A3,
    );
    hscPaintCentred(
      canvas,
      hscText('KANTO REGION', 8 * s, 0xA1B297, tracking: 2),
      left + 14 * s + 8,
      top,
      h,
    );
    final boxTop = top + (h - 12 * s) / 2;
    _swap(
      canvas,
      Rect.fromLTWH(left + width - 70 * s, boxTop, 70 * s, 12 * s),
      (i) {
        final p = hscText(
          '${_specimens[i].number} / 151',
          8 * s,
          0xA1B297,
          tracking: 2,
          line: 12 * s,
        );
        p.paint(canvas, Offset(left + width - p.width, boxTop));
      },
    );
    // The strip: each thumbnail places itself by its distance from the centre.
    final cx = l.w / 2, cy = top + h / 2;
    final p = _reduced ? hscRound(d.position) : d.position;
    for (var i = 0; i < 3; i++) {
      final slot = hscDistance(i, p), distance = slot.abs();
      final alpha = interpolate(
        distance,
        const [0, 1, 1.5],
        const [1, .42, .2],
      );
      final scale = interpolate(
        distance,
        const [0, 1],
        const [_stripSelected / _stripThumb, 1],
      );
      final half = _stripThumb * scale / 2, x = cx + slot * _stripStride;
      final art = HabitatSpecimenCarouselResources.arts.length == 3
          ? HabitatSpecimenCarouselResources.arts[i]
          : null;
      if (art == null) continue;
      canvas.drawImageRect(
        art,
        Rect.fromLTWH(0, 0, art.width.toDouble(), art.height.toDouble()),
        Rect.fromLTRB(x - half, cy - half, x + half, cy + half),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(255, 255, 255, alpha),
      );
    }
  }

  void _header(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s;
    final prev = l.previousButton;
    _icon(
      canvas,
      HscIcon.chevronLeft,
      prev.center.dx - 12.5 * s,
      prev.center.dy - 12.5 * s,
      25 * s,
      0xF3F4E9,
    );
    final heart = l.heartButton, size = 22 * s;
    final index = state.shownIndex;
    final on = state.favorites[index];
    final since = state.clock - state.favoriteAt[index];
    final k = ease(_swapEase, since / .3);
    final reduced = _reduced;
    void icon(String path, int color, bool shown) {
      final a = shown ? k : 1 - k;
      final pop = reduced ? 1.0 : (shown ? .25 + .75 * k : 1 - .75 * k);
      final blur = reduced ? 0.0 : (shown ? 4 * (1 - k) : 4 * k);
      paintGroup(canvas, heart.inflate(8), a, () {
        paintAbout(
          canvas,
          heart.center,
          () => _icon(
            canvas,
            path,
            heart.center.dx - size / 2,
            heart.center.dy - size / 2,
            size,
            color,
          ),
          scale: pop,
        );
      }, blur: blur < .25 ? 0 : blur);
    }

    icon(HscIcon.heartOutline, 0xD7E3D2, !on);
    icon(HscIcon.heart, 0xEDC591, on);
    if (on && !reduced && since < .52) {
      final t = ease(_pressEase, since / .52);
      final color = _favoriteBurst[index];
      for (var i = 0; i < 6; i++) {
        final angle = i / 6 * math.pi * 2 - math.pi / 2 + (i % 2) * .22;
        final reach = size * (.95 + (i % 3) * .12);
        final r = 2 * (1 + (.4 - 1) * t);
        canvas.drawCircle(
          heart.center + Offset(math.cos(angle), math.sin(angle)) * reach * t,
          r,
          _paint..color = rgb(color, 1 - t),
        );
      }
    }
  }

  void _hint(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    if (state.previewing) return;
    final s = l.s, clock = state.clock;
    // Shown after 1.6 s for 4.2 s, gone for good once the stage is touched.
    final touchedAt = math.min(5.8, state.firstTouch ?? 5.8);
    if (touchedAt <= 1.6 || clock < 1.6) return;
    final shown = clock < touchedAt;
    final k = shown
        ? ease(_pressEase, (clock - 1.6) / .3)
        : ease(_pressEase, (touchedAt - 1.6) / .3) *
              (1 - ease(_pressEase, (clock - touchedAt) / .2));
    if (k <= .001) return;
    final a = k;
    final lift = _reduced ? 0.0 : 4 * s * (1 - k);
    final pop = _reduced ? 1.0 : .96 + .04 * k;
    final tap = hscText(
      'Tap for its move',
      10 * s,
      0xD7E3D2,
      weight: FontWeight.w500,
      tracking: .2,
    );
    final hold = hscText(
      'Hold to pet',
      10 * s,
      0xD7E3D2,
      weight: FontWeight.w500,
      tracking: .2,
    );
    final gap = 6 * s;
    final width =
        10 * s * 2 + 12 * s * 2 + tap.width + hold.width + 3 * s + 4 + gap * 4;
    final height = 22 * s;
    final top = l.heroTop + l.heroHeight + 2 * s + lift;
    final rect = Rect.fromLTWH((l.w - width) / 2, top, width, height);
    paintGroup(canvas, rect.inflate(2), a, () {
      paintAbout(canvas, rect.center, () {
        final pill = RRect.fromRectAndRadius(rect, Radius.circular(11 * s));
        canvas
          ..drawRRect(pill, _paint..color = const Color(0x990B1411))
          ..drawRRect(
            pill.deflate(1 / 6),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1 / 3
              ..color = const Color(0x2ED4E4DA),
          );
        var x = rect.left + 10 * s;
        _icon(
          canvas,
          HscIcon.gestureTap,
          x,
          top + (height - 12 * s) / 2,
          12 * s,
          0xD7E3D2,
        );
        x += 12 * s + gap;
        hscPaintCentred(canvas, tap, x, top, height);
        x += tap.width + gap + 2;
        canvas.drawCircle(
          Offset(x + 1.5 * s, top + height / 2),
          1.5 * s,
          _paint..color = const Color(0x66D7E3D2),
        );
        x += 3 * s + 2 + gap;
        _icon(
          canvas,
          HscIcon.gestureTapHold,
          x,
          top + (height - 12 * s) / 2,
          12 * s,
          0xD7E3D2,
        );
        x += 12 * s + gap;
        hscPaintCentred(canvas, hold, x, top, height);
      }, scale: pop);
    });
  }

  // ---- Tabs and panels ----

  List<Rect> tabRects(HabitatSpecimenCarouselLayout l) {
    final s = l.s;
    var x = 27 * s;
    final top = l.tabsTop + 12;
    final out = <Rect>[];
    for (final t in _tabs) {
      final p = hscText(t, 11 * s, 0xF1F4E5, weight: FontWeight.w600);
      out.add(Rect.fromLTWH(x, top, p.width, p.height));
      x += p.width + 31 * s;
    }
    return out;
  }

  Color _elementColor(double position) {
    final x = position.clamp(0.0, 3.0);
    final i = math.min(2, x.floor());
    final f = x - i;
    final a = _elementColors[i], b = _elementColors[i + 1];
    double ch(int c, int shift) =>
        math.pow(((c >> shift) & 0xFF) / 255, 2.2).toDouble();
    double mix(int shift) => math
        .pow(ch(a, shift) + (ch(b, shift) - ch(a, shift)) * f, 1 / 2.2)
        .toDouble();
    return Color.fromRGBO(
      (mix(16) * 255).round(),
      (mix(8) * 255).round(),
      (mix(0) * 255).round(),
      1,
    );
  }

  void _panels(Canvas canvas, HabitatSpecimenCarouselLayout l) {
    final s = l.s, since = state.clock - state.tabAt, reduced = _reduced;
    final width = l.panelWidth, left = 27 * s;
    // Tabs.
    canvas.drawRect(
      Rect.fromLTWH(left, l.tabsTop, width, 1 / 3),
      _paint..color = const Color(0x19D4E4DA),
    );
    final rects = tabRects(l);
    final colorK = ease(_swapEase, since / .15);
    for (var i = 0; i < 3; i++) {
      final on = i == state.tab
          ? colorK
          : (i == state.tabFrom ? 1 - colorK : 0.0);
      final color = Color.lerp(rgb(0x8F9E8F), rgb(0xF1F4E5), on)!;
      final p = textPainter(
        _tabs[i],
        typeStyle(11 * s, color, weight: FontWeight.w600),
      );
      p.paint(canvas, rects[i].topLeft);
    }
    final from = rects[state.tabFrom], to = rects[state.tab];
    final u = reduced ? 1.0 : 1 - _springLeft(since, .38);
    final ux = from.left + (to.left - from.left) * u;
    final uw =
        math.min(21 * s, from.width) +
        (math.min(21 * s, to.width) - math.min(21 * s, from.width)) * u;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(ux, l.tabsTop + 12 + 11 * s * 1.2 + 12 * s - 2, uw, 2),
        const Radius.circular(2),
      ),
      _paint..color = rgb(0xE0EACC),
    );
    final reveal = reduced ? 1.0 : hscClamp(since / .9);
    final shownK = ease(_swapEase, since / .16);
    final box = Rect.fromLTWH(left, l.descriptionTop, width, l.contentHeight);
    for (var i = 0; i < 3; i++) {
      final shown = i == state.tab
          ? shownK
          : (i == state.tabFrom && state.tabFrom != state.tab
                ? 1 - shownK
                : 0.0);
      if (shown <= .001) continue;
      final rise = reduced ? 0.0 : (1 - shown) * 4 * s;
      canvas
        ..save()
        ..clipRect(box.inflate(6))
        ..translate(0, rise);
      paintGroup(canvas, box.inflate(6), shown, () {
        switch (i) {
          case 0:
            _swap(canvas, box, (j) {
              final p = hscText(
                _specimens[j].copy,
                11.5 * s,
                0xC4CEC0,
                tracking: .02,
                line: 19 * s,
                width: width,
              );
              canvas
                ..save()
                ..clipRect(box);
              p.paint(canvas, box.topLeft);
              canvas.restore();
            });
          case 1:
            _stats(canvas, l, box, reveal);
          default:
            _swap(canvas, box, (j) => _evolution(canvas, l, box, j, reveal));
        }
      });
      canvas.restore();
    }
  }

  /// 1 -> 0 of a critically damped duration spring ([ms] in seconds) [t] seconds after it began.
  double _springLeft(double t, double duration) {
    if (t <= 0) return 1;
    final k = _springK[duration] ??= hscStiffnessFor(1, 0, duration, 1);
    return spring(1, 0, t, stiffness: k, damping: 1).clamp(0.0, 1.0);
  }

  static final _springK = <double, double>{};

  void _stats(
    Canvas canvas,
    HabitatSpecimenCarouselLayout l,
    Rect box,
    double reveal,
  ) {
    final s = l.s, rowHeight = math.min(24 * s, l.contentHeight / 3);
    final columnWidth = (box.width - 22 * s) / 2;
    final p = d.position,
        from = p.floor() % 3,
        to = (from + 1) % 3,
        f = p - p.floorToDouble();
    final eased = f * f * (3 - 2 * f);
    final color = _elementColor(p);
    for (var index = 0; index < 6; index++) {
      final x = box.left + (index ~/ 3) * (columnWidth + 22 * s);
      final y = box.top + (index % 3) * rowHeight;
      hscPaintCentred(
        canvas,
        hscText(_statLabels[index], 9.5 * s, 0x9FAE9E, tracking: .3),
        x,
        y,
        rowHeight,
      );
      final valueRight = x + 44 * s + 26 * s - 10;
      _swap(
        canvas,
        Rect.fromLTWH(x + 44 * s, y + (rowHeight - 15 * s) / 2, 26 * s, 15 * s),
        (j) {
          final v = hscText(
            '${_specimens[j].stats[index]}',
            11.5 * s,
            0xF1F4E5,
            weight: FontWeight.w600,
            line: 15 * s,
            tabular: true,
          );
          v.paint(
            canvas,
            Offset(valueRight - v.width, y + (rowHeight - 15 * s) / 2),
          );
        },
      );
      final barLeft = x + 44 * s + 26 * s, barWidth = x + columnWidth - barLeft;
      final barTop = y + (rowHeight - 4 * s) / 2;
      final radius = Radius.circular(2 * s);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(barLeft, barTop, barWidth, 4 * s),
          radius,
        ),
        _paint..color = const Color(0x14FFFFFF),
      );
      final local = _reduced
          ? 1.0
          : 1 -
                math
                    .pow(1 - hscClamp((reveal - index * .075) / .6), 3)
                    .toDouble();
      final a = _specimens[from].stats[index], b = _specimens[to].stats[index];
      final value = a + (b - a) * eased;
      final fill = math.min(1.0, value / 150) * local;
      if (fill <= 0) continue;
      canvas
        ..save()
        ..translate(barLeft, 0)
        ..scale(fill, 1)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(0, barTop, barWidth, 4 * s),
            radius,
          ),
          _paint..color = color,
        )
        ..restore();
    }
  }

  void _evolution(
    Canvas canvas,
    HabitatSpecimenCarouselLayout l,
    Rect box,
    int index,
    double reveal,
  ) {
    final s = l.s, spec = _specimens[index], reduced = _reduced;
    final current = spec.evolution.indexWhere((e) => e.number == spec.number);
    final node = 40 * s, column = 74 * s, width = box.width;
    final centers = [column / 2, width / 2, width - column / 2];
    double out3(double t) => 1 - math.pow(1 - hscClamp(t), 3).toDouble();
    for (var link = 0; link < 2; link++) {
      final from = box.left + centers[link] + node / 2 + 6 * s;
      final to = box.left + centers[link + 1] - node / 2 - 6 * s;
      final y = box.top + node / 2 - .5;
      final w = math.max(0.0, to - from);
      canvas.drawRect(
        Rect.fromLTWH(from, y, w, 1),
        _paint..color = const Color(0x22D4E4DA),
      );
      final t = reduced ? 1.0 : (reveal - .12 - link * .16) / .45;
      final reached = link < current ? out3(t) : 0.0;
      if (reached > 0) {
        canvas.drawRect(
          Rect.fromLTWH(from, y, w * reached, 1),
          _paint..color = const Color(0x88E0EACC),
        );
      }
      final level = spec.evolution[link + 1].level;
      if (level != null) {
        final label = hscText(
          'Lv $level',
          8.5 * s,
          0xC9D4C3,
          weight: FontWeight.w600,
          tracking: .4,
        );
        final pw = label.width + 12 * s, ph = 18 * s;
        final rect = Rect.fromLTWH(from + (w - pw) / 2, y - 9 * s, pw, ph);
        final pill = RRect.fromRectAndRadius(rect, Radius.circular(9 * s));
        canvas
          ..drawRRect(pill, _paint..color = rgb(0x18241F))
          ..drawRRect(
            pill.deflate(1 / 6),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1 / 3
              ..color = const Color(0x2AD4E4DA),
          );
        hscPaintCentred(canvas, label, rect.left + 6 * s, rect.top, ph);
      }
    }
    for (var i = 0; i < spec.evolution.length; i++) {
      final stage = spec.evolution[i];
      final active = i == current;
      final eased = reduced ? 1.0 : out3((reveal - i * .16) / .5);
      if (eased <= .001) continue;
      final cx = box.left + centers[i];
      final center = Offset(cx, box.top + node / 2);
      paintGroup(
        canvas,
        Rect.fromCenter(
          center: center,
          width: column + 8,
          height: node * 2 + 20,
        ),
        eased,
        () {
          paintAbout(canvas, Offset(cx, box.top + box.height / 2), () {
            canvas.drawCircle(
              center,
              node / 2,
              _paint..color = Color(active ? 0x12FFFFFF : 0x08FFFFFF),
            );
            canvas.drawCircle(
              center,
              node / 2 - (active ? .5 : 1 / 6),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = active ? 1 : 1 / 3
                ..color = Color(active ? 0xAAE9EFD8 : 0x33D4E4DA),
            );
            if (active) {
              final art = HabitatSpecimenCarouselResources.arts.length == 3
                  ? HabitatSpecimenCarouselResources.arts[index]
                  : null;
              if (art != null) {
                canvas.drawImageRect(
                  art,
                  Rect.fromLTWH(
                    0,
                    0,
                    art.width.toDouble(),
                    art.height.toDouble(),
                  ),
                  Rect.fromCenter(
                    center: center,
                    width: node * .92,
                    height: node * .92,
                  ),
                  Paint()..filterQuality = FilterQuality.medium,
                );
              }
            } else {
              final number = hscText(
                '#${stage.number}',
                9.5 * s,
                0xA5B49D,
                weight: FontWeight.w600,
                tracking: .6,
                tabular: true,
              );
              number.paint(
                canvas,
                center - Offset(number.width / 2, number.height / 2),
              );
            }
            final name = hscText(
              stage.name,
              10 * s,
              active ? 0xF1F4E5 : 0x9FAE9E,
              weight: active ? FontWeight.w600 : FontWeight.w500,
              maxLines: 1,
            );
            name.paint(
              canvas,
              Offset(cx - name.width / 2, box.top + node + 6 * s),
            );
          }, scale: reduced ? 1 : .92 + .08 * eased);
        },
      );
    }
  }

  @override
  bool shouldRepaint(_Painter old) => false;
}
