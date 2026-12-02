import 'dart:math' as math;

/// One instant of the preview (Swift's `SendAmplifyPreviewPose`). Mutable so the frame loop
/// fills preallocated poses instead of making new ones.
class SendAmplifyPreviewPose {
  double scale = .16,
      right = 324,
      bodyY = 461,
      focus = 3,
      railFocus = 3,
      selection = 0,
      rotation = 0,
      stretch = 1,
      ink = 0,
      impact = 0,
      impactProgress = 0;

  int get selected => math.min(3, math.max(0, focus.roundToDouble().toInt()));

  void setRest() {
    scale = .16;
    right = 324;
    bodyY = 461;
    focus = 3;
    railFocus = 3;
    selection = 0;
    rotation = 0;
    stretch = 1;
    ink = 0;
    impact = 0;
    impactProgress = 0;
  }

  void copy(SendAmplifyPreviewPose o) {
    scale = o.scale;
    right = o.right;
    bodyY = o.bodyY;
    focus = o.focus;
    railFocus = o.railFocus;
    selection = o.selection;
    rotation = o.rotation;
    stretch = o.stretch;
    ink = o.ink;
    impact = o.impact;
    impactProgress = o.impactProgress;
  }

  /// this = a + (b - a) * p (this may be a or b).
  void mix(SendAmplifyPreviewPose a, SendAmplifyPreviewPose b, double p) {
    double v(double x, double y) => x + (y - x) * p;
    scale = v(a.scale, b.scale);
    right = v(a.right, b.right);
    bodyY = v(a.bodyY, b.bodyY);
    focus = v(a.focus, b.focus);
    railFocus = v(a.railFocus, b.railFocus);
    selection = v(a.selection, b.selection);
    rotation = v(a.rotation, b.rotation);
    stretch = v(a.stretch, b.stretch);
    ink = v(a.ink, b.ink);
    impact = v(a.impact, b.impact);
    impactProgress = v(a.impactProgress, b.impactProgress);
  }
}

/// The film and the four effects as functions of time (Swift's static pose functions).
abstract final class SendAmplifyPreviewMotion {
  static const loop = 8.0;
  static const names = ['Amplify', 'Lift', 'Whisper', 'Drift'];

  static double ease(double raw) {
    final u = math.min(1.0, math.max(0.0, raw));
    return u * u * (3 - 2 * u);
  }

  static final _rest = SendAmplifyPreviewPose();
  static final _tmp = SendAmplifyPreviewPose();

  /// The looping demonstration at `rawTime`.
  static void loopPose(SendAmplifyPreviewPose out, double rawTime) {
    final t = ((rawTime % loop) + loop) % loop;
    if (t < 1.1 || t >= 7) {
      out.setRest();
    } else if (t < 1.35) {
      eventPose(_tmp, 3, .25);
      out.mix(_rest, _tmp, ease((t - 1.1) / .25));
    } else if (t < 2.95) {
      eventPose(out, 3, t - 1.1);
    } else if (t < 4.1) {
      eventPose(out, 2, t - 2.95);
    } else if (t < 5.55) {
      eventPose(out, 1, t - 4.1);
    } else if (t < 6.65) {
      eventPose(out, 0, t - 5.55);
    } else {
      eventPose(_tmp, 0, 1.10);
      out.mix(_tmp, _rest, ease((t - 6.65) / .35));
    }
  }

  // time, width, height, bodyY, right, rotation
  static const _whisper = <List<double>>[
    [0.0, .5, .4, 416, 332, 0],
    [.05, 5.8, 4.4, 415.6, 331.9, 0],
    [.25, 34.9, 24.7, 370.4, 331.9, 0],
    [.55, 50.9, 37.8, 362.4, 329, 0],
    [1.15, 50.9, 37.8, 362.4, 329, 0],
  ];
  static const _lift = <List<double>>[
    [0.0, .5, .4, 375, 334.8, 0],
    [.0667, 11.6, 8.7, 366.8, 334.8, 0],
    [.30, 74.2, 55.3, 299.8, 327.5, 0],
    [.5667, 93.2, 68.4, 290.4, 324.6, 0],
    [.7333, 93.2, 68.4, 290.4, 324.6, 0],
    [1.2833, 40.8, 30.6, 315.1, 330.4, 0],
    [1.45, 40.8, 30.6, 315.1, 330.4, 0],
  ];
  static const _amplify = <List<double>>[
    [0.0, 40.8, 30.6, 315.1, 330.4, 0],
    [.0167, 141.2, 116.4, 333.3, 314.4, 12.1],
    [.05, 189.2, 155.7, 334.1, 309, 11.5],
    [.10, 240.2, 195, 329, 302, 9.5],
    [.1667, 285.3, 225.6, 312.2, 295.5, 5],
    [.20, 260.5, 203.8, 299.8, 299.8, 3],
    [.25, 206.7, 157.2, 283.8, 307, 1.36],
    [.30, 133.9, 101.9, 273.6, 320, -1.1],
    [.3333, 64, 48, 267.1, 329, 0],
    [.35, 37.8, 27.7, 262.7, 331.9, 0],
    [.45, 40.8, 30.6, 264.2, 330.4, 0],
    [1.10, 40.8, 30.6, 264.2, 330.4, 0],
  ];

  static final _values = List<double>.filled(6, 0);

  /// Each preview restarts at its own tiny seed. Row position never sets message scale.
  static void eventPose(SendAmplifyPreviewPose pose, int row, double time) {
    final t = math.max(0.0, time);
    pose
      ..setRest()
      ..focus = row.toDouble()
      ..railFocus = row.toDouble()
      ..selection = 1;
    if (row == 3) {
      pose
        ..scale = .14
        ..bodyY = 409.7
        ..right = 334.5
        ..ink = ease(t / .16);
      return;
    }
    final List<List<double>> frames;
    if (row == 2) {
      frames = _whisper;
    } else if (row == 1) {
      frames = _lift;
    } else {
      frames = _amplify;
      pose
        ..railFocus = 1 - ease(t / .17)
        ..impact = ease((t - .35) / .10) * (1 - ease((t - .48) / .27))
        ..impactProgress = ease((t - .35) / .23);
    }
    _sample(frames, t);
    final rotation = _values[5];
    pose.rotation = rotation;
    final angle = rotation.abs() * math.pi / 180;
    final c = math.cos(angle), sn = math.sin(angle);
    final determinant = math.max(.1, c * c - sn * sn);
    final width = _values[1], height = _values[2];
    final sx = math.max(.001, (width * c - height * sn) / (270 * determinant));
    final sy = math.max(.001, (height * c - width * sn) / (200 * determinant));
    pose
      ..scale = sx
      ..stretch = sy / sx
      ..bodyY = _values[3]
      ..right = _values[4];
  }

  /// Clamped cubic Hermite interpolation keeps the measured trajectory and continuous velocity.
  static void _sample(List<List<double>> frames, double time) {
    var i = -1;
    for (var j = 0; j < frames.length - 1; j++) {
      if (time < frames[j + 1][0]) {
        i = j;
        break;
      }
    }
    if (i < 0) {
      _values.setAll(0, frames.last);
      return;
    }
    final a = frames[i], b = frames[i + 1];
    final previous = frames[math.max(0, i - 1)];
    final next = frames[math.min(frames.length - 1, i + 2)];
    final duration = b[0] - a[0];
    final u = math.min(1.0, math.max(0.0, (time - a[0]) / duration));
    _values[0] = time;
    for (var key = 1; key < 6; key++) {
      final x = a[key], y = b[key];
      if (x == y) {
        _values[key] = x;
        continue;
      }
      final m0 = i == 0 ? 0.0 : (y - previous[key]) / (b[0] - previous[0]);
      final m1 = i + 2 == frames.length
          ? 0.0
          : (next[key] - x) / (next[0] - a[0]);
      final value =
          (2 * u * u * u - 3 * u * u + 1) * x +
          (u * u * u - 2 * u * u + u) * m0 * duration +
          (-2 * u * u * u + 3 * u * u) * y +
          (u * u * u - u * u) * m1 * duration;
      _values[key] = math.min(math.max(x, y), math.max(math.min(x, y), value));
    }
  }
}
