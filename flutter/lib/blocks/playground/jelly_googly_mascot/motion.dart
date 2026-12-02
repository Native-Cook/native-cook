import 'dart:math' as math;
import 'dart:ui';

/// The pokes, blink and flavour of one frame.
class JgmPoke {
  double squash = 0, blink = 0, flavour = 0;

  void set(double squash, double blink, double flavour) {
    this.squash = squash;
    this.blink = blink;
    this.flavour = flavour;
  }

  void copy(JgmPoke other) => set(other.squash, other.blink, other.flavour);
}

/// One frame: loop time, the jelly's target (relative to the screen centre), the pupils' target.
class JgmFrame {
  double time = 0;
  double targetX = 0, targetY = -40;
  double pupilsX = 0, pupilsY = -40;
  final poke = JgmPoke();
  bool manual = false;

  void rest() {
    time = 0;
    targetX = 0;
    targetY = -40;
    pupilsX = 0;
    pupilsY = -40;
    poke.set(0, 0, 0);
    manual = false;
  }
}

/// Automatic frames are pure functions of loop time (8 s): a ghost finger traces a figure, pokes at
/// 1.6, 4.3 and 7.0 s squash for 1.6 s, blink for 0.18 s and change the flavour over 0.3 s. Only the
/// finger's low-pass pupil filter carries state between frames (1 - exp(-14 dt)). After the last
/// touch, control blends back over 0.6 s from 2 s on.
class JgmMotion {
  static const loop = 8.0;
  static const _pokes = [1.6, 4.3, 7.0];

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double smooth(double v) {
    final u = clamp(v);
    return u * u * (3 - 2 * u);
  }

  static double wrapped(double v) => ((v % loop) + loop) % loop;

  static void ghost(double time, void Function(double x, double y) out) {
    final a = time / loop * math.pi * 2;
    out(
      150 * math.sin(a) + 30 * math.sin(3 * a),
      -40 + 120 * math.sin(2 * a) + 40 * math.cos(a),
    );
  }

  static double _gx = 0, _gy = 0;
  static void _setG(double x, double y) {
    _gx = x;
    _gy = y;
  }

  static double _squash(double x) =>
      x > 0 && x < 1.6 ? .16 * math.exp(-4 * x) * math.sin(13 * x) : 0;

  static void poke(double time, JgmPoke out) {
    var squash = 0.0, blink = 0.0, flavour = 0.0;
    for (final start in _pokes) {
      final x = time - start;
      squash += _squash(x);
      if (x > 0 && x < .18)
        blink = math.max(blink, math.sin(math.pi * x / .18));
      flavour += smooth(x / .3);
    }
    squash += _squash(time + loop - _pokes[2]);
    out.set(squash, blink, flavour.remainder(3));
  }

  /// The pure automatic frame at loop time [t] (the preview and the loop).
  static void autoFrame(double t, JgmFrame out) {
    final time = wrapped(t);
    out.time = time;
    ghost(time, _setG);
    out
      ..targetX = _gx
      ..targetY = _gy;
    ghost(wrapped(time - .12), _setG);
    out
      ..pupilsX = _gx
      ..pupilsY = _gy
      ..manual = false;
    poke(time, out.poke);
  }

  double _origin = 0,
      _lastFrame = 0,
      _lastTouch = -10,
      _userPoke = -10,
      _userFlavour = 0;
  double _fingerX = 0, _fingerY = 0;
  bool _touching = false;
  bool manual = false;
  final current = JgmFrame();
  final _auto = JgmFrame();

  void reset(double now) {
    _origin = now;
    _lastFrame = now;
    _lastTouch = -10;
    _userPoke = -10;
    _userFlavour = 0;
    _fingerX = _fingerY = 0;
    _touching = false;
    manual = false;
    current.rest();
  }

  /// Advances to [now] (the block's clock, seconds).
  JgmFrame frame(double now, {required bool autoPlay, required bool reduced}) {
    if (reduced) {
      current.rest();
      return current;
    }
    final dt = math.max(0.0, now - _lastFrame);
    _lastFrame = now;
    final t = autoPlay ? wrapped(now - _origin) : 0.0;
    if (autoPlay) {
      autoFrame(t, _auto);
    } else {
      _auto.rest();
      poke(0, _auto.poke);
    }
    current.time = t;
    if (manual) {
      final back = _touching ? 0.0 : smooth((now - _lastTouch - 2) / .6);
      final k = 1 - math.exp(-14 * dt);
      final px = current.pupilsX + (_fingerX - current.pupilsX) * k;
      final py = current.pupilsY + (_fingerY - current.pupilsY) * k;
      current
        ..targetX = _fingerX + (_auto.targetX - _fingerX) * back
        ..targetY = _fingerY + (_auto.targetY - _fingerY) * back
        ..pupilsX = px + (_auto.pupilsX - px) * back
        ..pupilsY = py + (_auto.pupilsY - py) * back;
      final x = now - _userPoke;
      final squash = _squash(x);
      final blink = x > 0 && x < .18 ? math.sin(math.pi * x / .18) : 0.0;
      final flavour = (_userFlavour + smooth(x / .3)).remainder(3);
      current.poke.set(squash, blink, back >= 1 ? _auto.poke.flavour : flavour);
      if (back >= 1) {
        manual = false;
        final shown = flavour.round() % 3;
        _origin = now - const [0.0, 2.0, 4.7][shown];
      }
    } else {
      current
        ..targetX = _auto.targetX
        ..targetY = _auto.targetY
        ..pupilsX = _auto.pupilsX
        ..pupilsY = _auto.pupilsY;
      if (autoPlay) {
        current.poke.copy(_auto.poke);
      } else {
        current.poke.set(0, 0, 0);
      }
    }
    current.manual = manual;
    return current;
  }

  void takeOver(double now, {required bool autoPlay}) {
    frame(now, autoPlay: autoPlay, reduced: false);
    if (!manual) {
      manual = true;
      _userFlavour = (current.poke.flavour.round() % 3).toDouble();
      _userPoke = -10;
    }
    _touching = true;
    _lastTouch = now;
  }

  void move(Offset point, double now) {
    _fingerX = point.dx;
    _fingerY = point.dy;
    _lastTouch = now;
  }

  void release(double now) {
    _touching = false;
    _lastTouch = now;
  }

  void tap(double now) {
    final x = now - _userPoke;
    _userFlavour = (_userFlavour + (x > 0 && x < 10 ? 1 : 0)).remainder(3);
    _userPoke = now;
    _lastTouch = now;
  }
}

/// The three flavours, mixed channel by channel (rounded to 8 bits as in Swift).
class JgmPalette {
  static const names = ['Lemon', 'Blueberry', 'Grape'];
  static const _lights = [0xFFE45C, 0x8FB0FF, 0xF2B8FF];
  static const _deeps = [0xF2A100, 0x3553E6, 0xA855E8];
  static const _rooms = [0xFFF3D6, 0xC3CDFF, 0xA98BF5];
  static const _inks = [0x4A3500, 0x14205E, 0x2B0F4F];

  Color light = const Color(0xFFFFE45C);
  Color deep = const Color(0xFFF2A100);
  Color room = const Color(0xFFFFF3D6);
  Color ink = const Color(0xFF4A3500);

  void update(double flavour) {
    final base = flavour.floor() % 3;
    final next = (base + 1) % 3;
    final u = flavour - flavour.floorToDouble();
    light = _mix(_lights[base], _lights[next], u);
    deep = _mix(_deeps[base], _deeps[next], u);
    room = _mix(_rooms[base], _rooms[next], u);
    ink = _mix(_inks[base], _inks[next], u);
  }

  static Color _mix(int a, int b, double u) {
    int channel(int shift) =>
        (((a >> shift) & 255) * (1 - u) + ((b >> shift) & 255) * u).round();
    return Color.fromARGB(255, channel(16), channel(8), channel(0));
  }
}
