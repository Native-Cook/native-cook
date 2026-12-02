import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

/// The card's state: how far the pop-up is open and its sideways look.
class PopUpQuestPose {
  double o = 0, yaw = 0;
}

abstract final class PopUpQuestCardMotion {
  static const loop = 9.0;
  static double clamp(double v) => math.min(1, math.max(0, v));
  static double smooth(double a, double b, double v) {
    final x = clamp((v - a) / (b - a));
    return x * x * (3 - 2 * x);
  }

  static double smoother(double v) {
    final x = clamp(v);
    return x * x * x * (x * (x * 6 - 15) + 10);
  }

  static double mix(double a, double b, double k) => a + (b - a) * k;

  /// Rest → the card opens (1–2 s) → the scene sways (2–5.8 s) → it closes (5.8–6.8 s) → rest.
  static PopUpQuestPose at(double time, PopUpQuestPose p) {
    final t = time % loop;
    var o = 0.0;
    if (t >= 1 && t < 2) {
      o = smoother(t - 1);
    } else if (t >= 2 && t < 5.8) {
      o = 1;
    } else if (t >= 5.8 && t < 6.8) {
      o = 1 - smoother(t - 5.8);
    }
    return p
      ..o = o
      ..yaw = t >= 2 && t < 5.8
          ? .22 * math.sin((t - 2) / 3.8 * 2 * math.pi)
          : 0;
  }
}

typedef _M = PopUpQuestCardMotion;

class PopUpQuestLayout {
  PopUpQuestLayout(this.w, this.h, this.top, this.bottom);
  final double w, h, top, bottom;

  double get sheetTop => (h * .46).roundToDouble();
  double get heroH => (h * .5).roundToDouble();

  Rect card(int i) {
    final cw = (w - 44) / 2;
    return Rect.fromLTWH(
      16 + (i % 2) * (cw + 12),
      top + 176 + (i ~/ 2) * 226,
      cw,
      214,
    );
  }

  Rect illustration(int i) {
    final c = card(i);
    return Rect.fromLTWH(c.left + 8, c.top + 8, c.width - 16, 138);
  }

  Rect get page => Rect.fromLTWH(26, top + 70, w - 52, sheetTop - top - 86);

  Rect frame(PopUpQuestPose pose, int active, bool reduced) {
    final a = illustration(active), b = page, e = reduced ? 1.0 : pose.o;
    return Rect.fromLTWH(
      _M.mix(a.left, b.left, e),
      _M.mix(a.top, b.top, e),
      _M.mix(a.width, b.width, e),
      _M.mix(a.height, b.height, e),
    );
  }

  Rect clip(PopUpQuestPose pose, int active, bool reduced) {
    final a = illustration(active), e = reduced ? 1.0 : pose.o;
    return Rect.fromLTWH(
      _M.mix(a.left, 0, e),
      _M.mix(a.top, 0, e),
      _M.mix(a.width, w, e),
      _M.mix(a.height, sheetTop + 40, e),
    );
  }

  double sheetY(double o) =>
      sheetTop + (1 - _M.smooth(.25, 1, o)) * (h - sheetTop + 40);

  bool same(PopUpQuestLayout o) =>
      o.w == w && o.h == h && o.top == top && o.bottom == bottom;

  /// The plane's projective homography (the Swift `ProjectionTransform`) into [into], a column-major
  /// 4x4 for `Canvas.transform`, mapping a layer's 1200 x 900 local space onto the screen.
  Float64List projection(
    PopUpQuestPose pose,
    int active,
    bool reduced,
    int layer,
    double hinge,
    Float64List into,
  ) {
    final f = frame(pose, active, reduced), e = reduced ? 1.0 : pose.o;
    final sc = _M.mix(
      math.max(f.width / 1000, f.height / 700),
      math.min(f.width / 1000, f.height / 700),
      e,
    );
    final phi = reduced ? 0.0 : .82 * _M.smooth(.15, 1, pose.o),
        yaw = reduced ? 0.0 : pose.yaw;
    final cy = math.cos(yaw),
        sy = math.sin(yaw),
        cp = math.cos(phi),
        sp = math.sin(phi);
    final page = layer == 1, s = (700 - hinge) * sc;
    final yV = page ? sc * cp : sc;
    final yC = page ? -800 * sc * cp : (-100 - hinge) * sc - s * cp;
    final zV = page ? sc * sp : 0.0;
    final zC = page ? -800 * sc * sp : -s * sp;
    final xa = cy * sc, xb = sy * zV, xc = -600 * sc * cy + sy * zC;
    final za = -sy * sc, zb = cy * zV, zc = 600 * sc * sy + cy * zC;
    final qa = -za / 760, qb = -zb / 760, qc = 1 - zc / 760;
    final mx = f.center.dx, my = f.bottom;
    into.fillRange(0, 16, 0);
    into[0] = xa + mx * qa; // x' from x
    into[1] = my * qa; // y' from x
    into[3] = qa; // w from x
    into[4] = xb + mx * qb;
    into[5] = yV + my * qb;
    into[7] = qb;
    into[10] = 1;
    into[12] = xc + mx * qc;
    into[13] = yC + my * qc;
    into[15] = qc;
    return into;
  }
}

/// The loop, the springs and the finger (PopUpQuestCardClock). Haptics go through [haptic]:
/// 0 light, 1 selection.
class PopUpQuestClock {
  PopUpQuestClock([this.haptic]);
  void Function(int kind)? haptic;
  final pose = PopUpQuestPose();
  int active = 0, pressed = -1;
  double _v = 0, _yawV = 0, target = 0, now = 0, lastTouch = -100;
  double loopT = 0, _o0 = 0;
  bool scripted = false, drag = false, _horizontal = false;

  void step(double wall, bool auto, bool reduced) {
    wall = math.min(.5, math.max(0, wall));
    now += wall;
    final dt = math.min(wall, .05);
    if (auto &&
        !reduced &&
        !drag &&
        now - lastTouch > 3.5 &&
        (scripted || (pose.o < .001 && target == 0))) {
      if (!scripted) {
        scripted = true;
        loopT = 7;
      }
      loopT = (loopT + wall) % _M.loop;
      _M.at(loopT, pose);
      if (active != 0 && pose.o == 0) active = 0;
      _v = 0;
      _yawV = 0;
      target = pose.o > .5 ? 1 : 0;
    } else {
      scripted = false;
      if (!drag) {
        final k = reduced ? 500.0 : 120.0, c = 2 * .86 * math.sqrt(k);
        _v += (k * (target - pose.o) - c * _v) * dt;
        pose.o += _v * dt;
        if (pose.o < 0) {
          pose.o = 0;
          _v = 0;
        }
        _yawV += (-160 * pose.yaw - 18 * _yawV) * dt;
        pose.yaw += _yawV * dt;
        if ((pose.o - target).abs() < .00001 &&
            _v.abs() < .0001 &&
            pose.yaw.abs() < .00001 &&
            _yawV.abs() < .0001) {
          pose
            ..o = target
            ..yaw = 0;
          _v = 0;
          _yawV = 0;
        }
      }
    }
  }

  bool get settled =>
      !drag && pose.o == target && _v == 0 && pose.yaw == 0 && _yawV == 0;

  bool moving(bool auto, bool reduced) =>
      auto && !reduced || !settled || pressed >= 0;

  void _touched() {
    scripted = false;
    lastTouch = now;
  }

  void open(int i) {
    haptic?.call(0);
    if (!(pose.o <= .02 || active == i)) return;
    active = i;
    target = 1;
    _touched();
  }

  void close() {
    haptic?.call(0);
    target = 0;
    _touched();
  }

  void panBegan(Offset translation, double heroH) {
    drag = true;
    _horizontal = translation.dx.abs() > translation.dy.abs();
    _o0 = pose.o;
    _v = 0;
    _touched();
    panChanged(translation, heroH);
  }

  void panChanged(Offset translation, double heroH) {
    if (_horizontal) {
      pose.yaw = (translation.dx * .0022).clamp(-.45, .45);
    } else {
      pose.o = _M.clamp(_o0 - math.max(0, translation.dy) / (heroH * .9));
    }
    lastTouch = now;
  }

  void panEnded(Offset velocity, double heroH) {
    if (!drag) return;
    drag = false;
    if (_horizontal) {
      _yawV = velocity.dx * .0015;
    } else {
      final closing = pose.o < .75 || velocity.dy > 700;
      target = closing ? 0 : 1;
      _v = -velocity.dy / (heroH * .9);
      if (closing) haptic?.call(1);
    }
    lastTouch = now;
  }
}
