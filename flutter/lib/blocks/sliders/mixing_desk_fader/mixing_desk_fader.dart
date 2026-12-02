import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/mesh3d.dart';
import '../../../shared/paint_kit.dart';
import 'controller.dart';
import 'motion.dart';

typedef _M = MixerMotion;

// Mixing Desk Fader: a podcast recording app around a real 3D four-channel mixing desk (the Kotlin
// twin's mixer.glb drawn with the shared software renderer): brushed aluminium on a charcoal wedge
// between walnut cheeks, a fader, an eight-LED meter, a lit mute button and a gain knob per
// channel. The film rides two faders (Host settles on 0 dB), mutes SFX, recalls the Interview
// preset (every fader and knob glides there) and then Intro, in one 10 s loop.
//
// Touch: drag any fader (it snaps lightly at 0 dB), tap a mute button, pick a preset. 2 s after the
// last touch Intro is recalled and the film restarts. Reduce Motion: the Interview mix with the
// meters standing still; touches change the pose at once.

class MixingDeskFader extends StatefulWidget {
  const MixingDeskFader({
    super.key,
    this.autoPlay = true,
    this.previewTime,
    this.onFader,
    this.onMute,
  });

  static const loop = MixerMotion.loop;

  /// The model's asset key.
  static const model = 'lib/blocks/sliders/mixing_desk_fader/assets/mixer.glb';

  final bool autoPlay;

  /// Freezes the film at one moment (taken `% loop`) and switches touch off.
  final double? previewTime;

  /// A finger moved a fader (channel, 0..1 of its travel; 0.75 is 0 dB).
  final void Function(int channel, double value)? onFader;

  /// A finger muted or unmuted a channel.
  final void Function(int channel, bool muted)? onMute;

  /// Loads the model (tests call it inside `runAsync`).
  static Future<void> loadResources() async {
    final mesh = await Mesh3D.load(model);
    // wait for the textures, so the first paint shows the whole desk
    for (var i = 0; i < 400 && !MeshPainter.ready(mesh); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  @override
  State<MixingDeskFader> createState() => MixingDeskFaderState();
}

enum _Touch { none, pending, fader, refused, preset }

class MixingDeskFaderState extends State<MixingDeskFader>
    with SingleTickerProviderStateMixin, EngineClock {
  late MixerController _c = MixerController(
    autoPlay: widget.autoPlay,
    reduced: false,
  );
  final _repaint = ValueNotifier<int>(0);
  MeshScene? _scene;
  double? _shownAt;

  _Touch _touch = _Touch.none;
  int? _pointer;
  Offset _down = Offset.zero;
  int _presetDown = -1;
  final _velocity = VelocityTracker.withKind(PointerDeviceKind.touch);

  _Layout? _layout;

  bool get _previewing => widget.previewTime != null;

  /// The film's clock and pose (read by tests).
  MixerController get controller => _c;

  @override
  void initState() {
    super.initState();
    final cached = Mesh3D.cached(MixingDeskFader.model);
    if (cached != null) {
      _scene = MeshScene(cached);
    } else {
      Mesh3D.load(MixingDeskFader.model).then((m) {
        if (!mounted) return;
        _scene = MeshScene(m);
        wake();
        _repaint.value++;
      });
    }
  }

  @override
  void onReducedMotion(bool reduced) {
    _c = MixerController(autoPlay: widget.autoPlay, reduced: reduced);
    _repaint.value++;
  }

  bool get _meshReady {
    final s = _scene;
    return s != null && MeshPainter.ready(s.mesh);
  }

  /// The stage fades in over 0.32 s once the model is drawn.
  double get _shown {
    if (_previewing || reducedMotion) return 1;
    final at = _shownAt;
    if (at == null) return 0;
    final x = clamp01((now - at) / .32);
    return x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
  }

  @override
  bool get moving {
    if (_previewing) return !_meshReady;
    if (!_c.ready) return true;
    if (reducedMotion) return _shownAt == null;
    return true;
  }

  @override
  void onTick(double now, double dt) {
    if (!_c.ready && _meshReady) {
      _c.markReady();
      _shownAt = now;
    }
    _repaint.value++;
  }

  /// Fills the controller's frame for this moment.
  void _frame() {
    final p = widget.previewTime;
    if (p != null) {
      _c.preview(p % _M.loop);
    } else {
      _c.frame(now);
    }
  }

  // MARK: touch

  void _onDown(PointerDownEvent e) {
    final l = _layout;
    if (_previewing || l == null || _pointer != null) return;
    _pointer = e.pointer;
    _down = e.localPosition;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    if (l.picker.inflate(4).contains(e.localPosition)) {
      _touch = _Touch.preset;
      _presetDown = l.presetAt(e.localPosition.dx);
      return;
    }
    if (!l.stage.contains(e.localPosition)) {
      _touch = _Touch.refused;
      return;
    }
    _touch = _Touch.pending;
    _c.pick(e.localPosition, l.stage.width, l.stage.height, now);
  }

  void _onMove(PointerMoveEvent e) {
    if (e.pointer != _pointer) return;
    _velocity.addPosition(e.timeStamp, e.localPosition);
    final tr = e.localPosition - _down;
    switch (_touch) {
      case _Touch.pending:
        if (tr.dx.abs() > 40) {
          _touch = _Touch.refused;
        } else if (tr.dy.abs() > 6) {
          _touch = _c.dragBegan(now) ? _Touch.fader : _Touch.refused;
          wake();
        }
      case _Touch.fader:
        if (_c.dragMoved(tr, now)) HapticFeedback.selectionClick();
        _repaint.value++;
      default:
        break;
    }
  }

  void _onUp(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final l = _layout!;
    final tr = e.localPosition - _down;
    switch (_touch) {
      case _Touch.fader:
        final v = _velocity.getVelocity().pixelsPerSecond;
        final r = _c.dragEnded(v, now);
        if (r != null) widget.onFader?.call(r.$1, r.$2);
      case _Touch.pending when tr.distance <= 10:
        _c.dragCancelled(now);
        final r = _c.tap(e.localPosition, l.stage.width, l.stage.height, now);
        if (r != null) {
          HapticFeedback.lightImpact();
          widget.onMute?.call(r.$1, r.$2);
        }
      case _Touch.preset:
        final p = l.presetAt(e.localPosition.dx);
        if (l.picker.inflate(12).contains(e.localPosition) && p == _presetDown)
          _choose(p);
      default:
        _c.dragCancelled(now);
    }
    _end();
  }

  void _onCancel(PointerCancelEvent e) {
    if (e.pointer != _pointer) return;
    _c.dragCancelled(now);
    _end();
  }

  void _end() {
    _touch = _Touch.none;
    _pointer = null;
    _presetDown = -1;
    wake();
    _repaint.value++;
  }

  void _choose(int p) {
    _frame();
    if (p == _c.preset) return;
    HapticFeedback.selectionClick();
    _c.choose(p, now);
    wake();
    _repaint.value++;
  }

  @override
  void dispose() {
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(
          box.hasBoundedWidth ? box.maxWidth : mq.size.width,
          box.hasBoundedHeight ? box.maxHeight : mq.size.height,
        );
        final l = _layout = _Layout(size, mq.padding);
        return Semantics(
          container: true,
          label: 'Mixing desk',
          hint: 'Drag a fader up or down; tap a mute button',
          child: Stack(
            children: [
              Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _onDown,
                onPointerMove: _onMove,
                onPointerUp: _onUp,
                onPointerCancel: _onCancel,
                child: CustomPaint(size: size, painter: _MixerPainter(this, l)),
              ),
              for (var i = 0; i < _M.presetNames.length; i++)
                Positioned.fromRect(
                  rect: l.presetCell(i),
                  child: Semantics(
                    button: true,
                    selected: _c.preset == i,
                    label: '${_M.presetNames[i]} preset',
                    onTap: () => _choose(i),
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

// MARK: layout

class _Layout {
  _Layout(this.size, EdgeInsets insets) : top = insets.top {
    final w = size.width, h = size.height;
    final sheetH = panelH + insets.bottom;
    final stageH = math.max(260.0, h - sheetH + panelR);
    stage = Rect.fromLTWH(0, 0, w, stageH);
    sheet = Rect.fromLTWH(0, h - sheetH, w, sheetH);
    final inner = math.min(w, 560) - gutter * 2;
    final x = (w - inner) / 2;
    final y = sheet.top + topPad;
    head = Rect.fromLTWH(x, y, inner, headH);
    picker = Rect.fromLTWH(x, head.bottom + gap, inner, pickerH);
    strips = Rect.fromLTWH(x, picker.bottom + gap, inner, stripsH);
  }

  static const gutter = 20.0;
  static const panelR = 28.0;
  static const topPad = 18.0;
  static const headH = 30.0;
  static const gap = 14.0;
  static const pickerH = 36.0;
  static const stripsH = 62.0;
  static const bottomGap = 16.0;
  static const panelH =
      topPad + headH + gap + pickerH + gap + stripsH + bottomGap;
  static const dot = 44.0;

  final Size size;
  final double top;
  late final Rect stage, sheet, head, picker, strips;

  /// The segmented control's track (the system control is 32 pt tall inside its 36 pt frame).
  Rect get track =>
      Rect.fromLTWH(picker.left, picker.top + 2, picker.width, 32);

  Rect presetCell(int i) {
    final w = picker.width / _M.presetNames.length;
    return Rect.fromLTWH(picker.left + i * w, picker.top, w, picker.height);
  }

  int presetAt(double x) =>
      ((x - picker.left) / picker.width * _M.presetNames.length).floor().clamp(
        0,
        _M.presetNames.length - 1,
      );
}

// MARK: painting

class _MixerPainter extends CustomPainter {
  _MixerPainter(this.s, this.l) : super(repaint: s._repaint);

  final MixingDeskFaderState s;
  final _Layout l;

  static final _fill = Paint();
  static final _camera = MeshCamera(near: _M.near, far: _M.far);
  static final _lighting =
      MeshLighting(
          keyDirX: _M.keyDirection.x,
          keyDirY: _M.keyDirection.y,
          keyDirZ: _M.keyDirection.z,
          keyColor: const Color(0xFFFFF1E0),
          keyIntensity: 1.1,
          fillDirX: _M.fillDirection.x,
          fillDirY: _M.fillDirection.y,
          fillDirZ: _M.fillDirection.z,
          fillColor: const Color(0xFFE4ECFF),
          fillIntensity: .3,
          skyColor: const Color(0xFFE2E2E4),
          groundColor: const Color(0xFF2A2622),
          ambientIntensity: .6,
          rimColor: const Color(0xFFFFF4E6),
          rimIntensity: .2,
          specularIntensity: .7,
        )
        // the studio the brushed plate reflects: a dark room, and one wide softbox that lands on the
        // plate's lower right, Filament's IBL sheen as far as per-vertex lighting can carry it
        ..envFloorColor = const Color(0xFF1A1714)
        ..envSkyColor = const Color(0xFF1E1C1A)
        ..envHorizonColor = const Color(0xFF4A4642)
        ..softboxCenters = const [.3]
        ..softboxWidth = .2
        ..softboxIntensity = 1.4;

  static final _nodes = <Matrix4>[
    for (var i = 0; i < 12; i++) Matrix4.identity(),
  ];
  static const _names = [
    'Fader0', 'Fader1', 'Fader2', 'Fader3', //
    'Knob0', 'Knob1', 'Knob2', 'Knob3',
    'Mute0', 'Mute1', 'Mute2', 'Mute3',
  ];
  static final _ledNames = [
    for (var c = 0; c < _M.channels; c++)
      for (var i = 0; i < _M.leds; i++) 'Led${c}_$i',
  ];
  static const _feet = ['Foot0', 'Foot1', 'Foot2', 'Foot3'];

  /// The model's top-level parts and the order they are painted in (indices into [_parts]).
  static const _parts = [
    'Sweep',
    'MixerShadow',
    'Chassis',
    'Deck',
    'CheekL',
    'CheekR',
  ];
  static const _layers = [
    [0, 1],
    [2],
    [3],
    [4, 5],
  ];

  /// The Deck's children but its plate (the GLB's names).
  static final _deckParts = [
    for (var c = 0; c < _M.channels; c++) ...[
      for (final d in const ['0', '10', '30', '+10']) 'Db${c}_$d',
      for (final p in const [
        'Fader',
        'Knob',
        'KnobScale',
        'MeterWell',
        'Mute',
        'MuteBezel',
        'MuteLabel',
        'Name',
      ])
        '$p$c',
      for (final p in const ['NameDot', 'Slot', 'Ticks']) '$p$c',
    ],
    ..._ledNames,
    'Rule0',
    'Rule1',
    'Rule2',
    'Screw0.120.01',
    'Screw0.120.19',
    'Screw-0.120.01',
    'Screw-0.120.19',
  ];
  static const _lampNames = [
    'MuteLamp0',
    'MuteLamp1',
    'MuteLamp2',
    'MuteLamp3',
  ];

  /// The bloom next to each light, per unit of its emissive strength (Swift's haloGain on screen).
  static const _haloGain = .03;
  static const _glowSteps = 48.0;

  /// What each LED and lamp shows now, in 1/48 steps, so a frame writes only what changed.
  final _glow = List<int>.filled(_M.channels * (_M.leds + 1), -1);
  MeshScene? _posed;

  @override
  void paint(Canvas canvas, Size size) {
    final c = s._c;
    s._frame();
    canvas.drawRect(Offset.zero & size, _fill..color = rgb(_M.backdrop));

    // the stage
    final st = l.stage;
    canvas
      ..save()
      ..clipRect(st);
    final scene = s._scene;
    if (scene != null && s._meshReady) {
      _pose(scene, c, st);
      paintGroup(canvas, st, s._shown, () => _drawDesk(canvas, scene, c, st));
    }
    if (c.filming) _deskGhost(canvas, c, st);
    // the backdrop's colour over the top of the sweep, so the status bar and the name sit on one tone
    final fadeH = l.top + 64;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, st.width, fadeH),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, fadeH),
          [rgb(_M.backdrop), rgb(_M.backdrop, .6), rgb(_M.backdrop, 0)],
          [0, .55, 1],
        ),
    );
    canvas.restore();

    _header(canvas);
    _sheet(canvas, c);
  }

  // MARK: the desk

  void _pose(MeshScene scene, MixerController c, Rect st) {
    if (!identical(_posed, scene)) {
      _posed = scene;
      _glow.fillRange(0, _glow.length, -1);
    }
    final aspect = st.width / st.height;
    final e = _M.eye(c.lean);
    _camera
      ..eyeX = e.x
      ..eyeY = e.y
      ..eyeZ = e.z
      ..targetX = _M.target.x
      ..targetY = _M.target.y
      ..targetZ = _M.target.z
      ..fovYDegrees = 2 * math.atan(_M.tanHalfFovY(aspect)) * 180 / math.pi;

    final p = c.pose;
    for (var ch = 0; ch < _M.channels; ch++) {
      final b = _M.faderBase[ch];
      scene.setNodeTransform(
        _names[ch],
        _nodes[ch]..setTranslationRaw(b.x, b.y, b.z - p[ch] * _M.travel),
      );
      final k = _M.knobPos[ch];
      scene.setNodeTransform(
        _names[4 + ch],
        _nodes[4 + ch]
          ..setRotationY(_M.knobRad(p[4 + ch]))
          ..setTranslationRaw(k.x, k.y, k.z),
      );
      final mute = p[8 + ch];
      final mp = _M.mutePos[ch];
      scene.setNodeTransform(
        _names[8 + ch],
        _nodes[8 + ch]
          ..setTranslationRaw(mp.x, mp.y - mute * _M.muteTravel, mp.z),
      );

      final lampLevel = ((1 - mute) * _glowSteps).round();
      final li = _M.channels * _M.leds + ch;
      if (_glow[li] != lampLevel) {
        _glow[li] = lampLevel;
        scene.setMaterialEmissive(
          _lampNames[ch],
          _emission(_M.lampRGB, _M.lampOn * lampLevel / _glowSteps),
        );
      }
      final level = _M.meterAt(
        ch,
        c.signal,
        fader: p[ch],
        knob: p[4 + ch],
        mute: mute,
      );
      for (var i = 0; i < _M.leds; i++) {
        final idx = ch * _M.leds + i;
        final q = (_M.ledAt(level, i) * _glowSteps).round();
        if (_glow[idx] == q) continue;
        _glow[idx] = q;
        scene.setMaterialEmissive(
          _ledNames[idx],
          _emission(_ledColour(i), _M.ledOn * q / _glowSteps),
        );
      }
    }
    scene.root = Matrix4.identity();
  }

  static V3 _ledColour(int i) => i == _M.leds - 1
      ? _M.ledRed
      : (i == _M.leds - 2 ? _M.ledAmber : _M.ledGreen);

  /// A Filament emissive strength as a linear emission (the renderer tone-maps it); [k] maps the
  /// strength 5 of a lit LED to a full channel.
  static Color? _emission(V3 c, double e) {
    if (e <= .001) return null;
    const k = .24;
    return Color.from(
      alpha: 1,
      red: _srgb(clamp01(c.x * e * k)),
      green: _srgb(clamp01(c.y * e * k)),
      blue: _srgb(clamp01(c.z * e * k)),
    );
  }

  static double _srgb(double v) =>
      v <= .0031308 ? 12.92 * v : 1.055 * math.pow(v, 1 / 2.4) - .055;

  void _drawDesk(Canvas canvas, MeshScene scene, MixerController c, Rect st) {
    // No z-buffer, and the sort is per triangle: the parts that lie on each other (floor, contact
    // shadow, chassis wedge, deck, walnut cheeks) are drawn as separate layers from the back. The
    // feet sit under the chassis and would only show through the sort.
    for (final f in _feet) {
      scene.setNodeVisible(f, false);
    }
    for (final layer in _layers) {
      for (var i = 0; i < _parts.length; i++) {
        scene.setNodeVisible(_parts[i], layer.contains(i));
      }
      if (layer.contains(3)) {
        // the deck: its plate first, then everything printed on and standing in it
        for (final n in _deckParts) {
          scene.setNodeVisible(n, false);
        }
        MeshPainter.paint(canvas, st, scene, _camera, _lighting);
        scene.setNodeVisible('Plate', false);
        for (final n in _deckParts) {
          scene.setNodeVisible(n, true);
        }
        MeshPainter.paint(canvas, st, scene, _camera, _lighting);
        scene.setNodeVisible('Plate', true);
        continue;
      }
      MeshPainter.paint(canvas, st, scene, _camera, _lighting);
    }
    _halos(canvas, c, st);
  }

  static final _halo = Paint()..blendMode = BlendMode.plus;

  /// Filament's bloom round the lit LEDs and lamps: soft additive glows lying on the deck.
  void _halos(Canvas canvas, MixerController c, Rect st) {
    final k = c.lean;
    final p = c.pose;
    for (var ch = 0; ch < _M.channels; ch++) {
      final level = _M.meterAt(
        ch,
        c.signal,
        fader: p[ch],
        knob: p[4 + ch],
        mute: p[8 + ch],
      );
      final x = -.0775 + .06 * ch;
      for (var i = 0; i < _M.leds; i++) {
        final q = _M.ledAt(level, i);
        if (q <= .01) continue;
        _glowAt(
          canvas,
          (x: x, y: .0027, z: -.062 - i * .0079),
          .0168,
          .0048,
          .0058,
          _ledColour(i),
          _M.ledOn * q,
          k,
          st,
        );
      }
      final lamp = 1 - p[8 + ch];
      if (lamp > .01) {
        final m = _M.mutePos[ch];
        _glowAt(
          canvas,
          (x: m.x, y: m.y + .0063 - p[8 + ch] * _M.muteTravel, z: m.z),
          .0252,
          .0132,
          .0086,
          _M.lampRGB,
          _M.lampOn * lamp,
          k,
          st,
        );
      }
    }
  }

  void _glowAt(
    Canvas canvas,
    V3 at,
    double w,
    double iw,
    double ih,
    V3 col,
    double e,
    double k,
    Rect st,
  ) {
    final ctr = _M.project(_M.deckToWorld(at), k, st.width, st.height);
    final ex = _M.project(
      _M.deckToWorld((x: at.x + iw / 2, y: at.y, z: at.z)),
      k,
      st.width,
      st.height,
    );
    final ez = _M.project(
      _M.deckToWorld((x: at.x, y: at.y, z: at.z + ih / 2)),
      k,
      st.width,
      st.height,
    );
    final hx = (ex - ctr).distance, hz = (ez - ctr).distance;
    // the margin round the light, in points: the glow's falloff
    final margin = ((w - iw) / 2) / (iw / 2) * hx;
    final g = _haloGain * e * 2.2;
    _halo
      ..color = Color.from(
        alpha: 1,
        red: clamp01(col.x * g),
        green: clamp01(col.y * g),
        blue: clamp01(col.z * g),
      )
      ..maskFilter = MaskFilter.blur(
        BlurStyle.normal,
        math.max(.5, margin * .45),
      );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: ctr, width: hx * 2, height: hz * 2),
        Radius.circular(hz * .5),
      ),
      _halo,
    );
  }

  void _deskGhost(Canvas canvas, MixerController c, Rect st) {
    final g = _M.deskGhost(c.t);
    if (g.opacity <= .001) return;
    final at = g.mute
        ? _M.muteOnScreen(g.channel, c.lean, st.width, st.height)
        : _M.capOnScreen(
            g.channel,
            c.pose[g.channel],
            c.lean,
            st.width,
            st.height,
          );
    _ghost(canvas, at, g.opacity * .9, g.pressed, .18, .6);
  }

  static final _stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  void _ghost(
    Canvas canvas,
    Offset at,
    double opacity,
    double pressed,
    double fill,
    double ring,
  ) {
    final r = _Layout.dot / 2 * (1 - .16 * pressed);
    canvas.drawCircle(at, r, _fill..color = rgb(_M.ink, fill * opacity));
    canvas.drawCircle(
      at,
      r - .75 * (1 - .16 * pressed),
      _stroke..color = rgb(_M.ink, ring * opacity),
    );
  }

  void _header(Canvas canvas) {
    final app = textPainter(
      _M.app,
      typeStyle(17, rgb(_M.ink), weight: FontWeight.w600),
    );
    final studio = textPainter(_M.studio, typeStyle(15, rgb(_M.mute)));
    final y = l.top + 10;
    final appA = app.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final studioA = studio.computeDistanceToActualBaseline(
      TextBaseline.alphabetic,
    );
    final above = math.max(appA, studioA);
    final below = math.max(app.height - appA, studio.height - studioA);
    final baseline = y + (22 - above - below) / 2 + above;
    paintBaseline(canvas, app, _Layout.gutter, baseline);
    paintBaseline(
      canvas,
      studio,
      l.size.width - _Layout.gutter,
      baseline,
      anchor: 1,
    );
  }

  // MARK: the sheet

  void _sheet(Canvas canvas, MixerController c) {
    final sh = l.sheet;
    const r = Radius.circular(_Layout.panelR);
    final shape = RRect.fromRectAndCorners(sh, topLeft: r, topRight: r);
    canvas.drawRRect(
      shape.shift(const Offset(0, -8)),
      Paint()
        ..color = const Color.fromRGBO(0, 0, 0, .45)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    canvas.drawRRect(shape, _fill..color = rgb(_M.panel));
    // the hairline round the top: the sheet's outline squeezed into its top 28 pt, as SwiftUI draws it
    final edge = RRect.fromRectAndCorners(
      Rect.fromLTWH(sh.left, sh.top, sh.width, _Layout.panelR),
      topLeft: r,
      topRight: r,
    );
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTWH(sh.left, sh.top - 1, sh.width, _Layout.panelR + 1),
      )
      ..drawRRect(
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .33
          ..color = const Color.fromRGBO(255, 255, 255, .14),
      )
      ..restore();

    // the head: episode and REC
    final head = l.head;
    final ep = textPainter(
      _M.episode,
      typeStyle(20, rgb(_M.ink), weight: FontWeight.w700, kerning: -.3),
    );
    ep.paint(canvas, Offset(head.left, head.center.dy - ep.height / 2));
    final rec = textPainter(
      'REC',
      typeStyle(13, rgb(_M.rec), weight: FontWeight.w700, kerning: .4),
    );
    final pillW = 10 + 8 + 6 + rec.width + 10;
    final pill = Rect.fromLTWH(
      head.right - pillW,
      head.center.dy - 13,
      pillW,
      26,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(pill, const Radius.circular(13)),
      _fill..color = rgb(_M.rec, .14),
    );
    final breath =
        .45 +
        .55 * (.5 + .5 * math.cos(2 * math.pi * _M.recBreaths * c.t / _M.loop));
    canvas.drawCircle(
      Offset(pill.left + 14, pill.center.dy),
      4,
      _fill..color = rgb(_M.rec, breath),
    );
    rec.paint(canvas, Offset(pill.left + 24, pill.center.dy - rec.height / 2));

    _segmented(canvas, c);
    _strips(canvas, c);

    if (c.filming) {
      final g = _M.presetGhost(c.t);
      if (g.opacity > .001) {
        _ghost(
          canvas,
          l.presetCell(g.preset).center,
          g.opacity * .9,
          g.pressed,
          .14,
          .5,
        );
      }
    }
  }

  void _segmented(Canvas canvas, MixerController c) {
    final tr = l.track;
    final n = _M.presetNames.length;
    canvas.drawRRect(
      RRect.fromRectAndRadius(tr, Radius.circular(tr.height / 2)),
      _fill..color = const Color(0xFF2E2E30),
    );
    final w = (tr.width - 4) / n;
    final thumb = Rect.fromLTWH(
      tr.left + 2 + c.thumb * w,
      tr.top + 2,
      w,
      tr.height - 4,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(thumb, Radius.circular(thumb.height / 2)),
      _fill..color = const Color(0xFF666669),
    );
    for (var i = 0; i < n; i++) {
      final sel = 1 - clamp01((c.thumb - i).abs());
      final text = textPainter(
        _M.presetNames[i],
        typeStyle(
          14,
          const Color(0xFFFFFFFF),
          weight: sel > .5 ? FontWeight.w500 : FontWeight.w400,
        ),
      );
      final cx = tr.left + 2 + (i + .5) * w;
      text.paint(
        canvas,
        Offset(cx - text.width / 2, tr.center.dy - text.height / 2),
      );
    }
  }

  static final _rule = Paint()..color = rgb(_M.ink, .09);

  void _strips(Canvas canvas, MixerController c) {
    final r = l.strips;
    final shape = RRect.fromRectAndRadius(r, const Radius.circular(16));
    canvas.drawRRect(shape, _fill..color = rgb(_M.card));
    canvas.drawRRect(
      shape.deflate(.165),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .33
        ..color = rgb(_M.ink, .09),
    );
    final cw = r.width / _M.channels;
    final p = c.pose;
    for (var ch = 0; ch < _M.channels; ch++) {
      final x = r.left + ch * cw;
      if (ch > 0)
        canvas.drawRect(Rect.fromLTWH(x, r.center.dy - 17, .33, 34), _rule);
      final top = r.center.dy - 20;
      canvas.drawCircle(
        Offset(x + 12 + 3.5, top + 9),
        3.5,
        _fill..color = rgb(_M.channelColours[ch]),
      );
      final name = textPainter(_M.names[ch], typeStyle(13, rgb(_M.mute)));
      name.paint(canvas, Offset(x + 12 + 7 + 6, top + 9 - name.height / 2));
      final db = textPainter(
        _M.dbLabel(p[ch], p[8 + ch]),
        typeStyle(15, rgb(_M.ink), weight: FontWeight.w600, tabular: true),
      );
      final room = cw - 12 - 4;
      final scale = db.width > room ? math.max(.8, room / db.width) : 1.0;
      final y = top + 20 + 10;
      if (scale < 1) {
        paintAbout(
          canvas,
          Offset(x + 12, y),
          () => db.paint(canvas, Offset(x + 12, y - db.height / 2)),
          scale: scale,
        );
      } else {
        db.paint(canvas, Offset(x + 12, y - db.height / 2));
      }
    }
  }

  @override
  bool shouldRepaint(_MixerPainter old) =>
      !identical(old.l, l) || !identical(old.s, s);
}
