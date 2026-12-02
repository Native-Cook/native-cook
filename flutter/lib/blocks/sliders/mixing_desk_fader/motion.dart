import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// A point or direction in glTF space (y up, metres, the floor is y = 0, the desk faces +z).
typedef V3 = ({double x, double y, double z});

/// One loop time drives the film: the faders, knobs and mutes are a pure function of t, and the
/// meters are periodic signals of t, so t = loop gives the same frame as t = 0.
///
///  0.00 - 0.95  rest: the Intro preset (music up), meters moving
///  0.95 - 1.95  a finger rides Music down to 0.40
///  2.35 - 3.25  a finger brings Host up to 0 dB, where it settles exactly
///  3.90         SFX is muted: its button sinks, its light and its meter go out (0.16 s)
///  5.00         Interview is tapped: all four faders and knobs glide there (1.1 s, 70 ms apart)
///  7.40         Intro is tapped: everything glides back, SFX comes on again
///  8.71 - 10.0  rest; last frame = first frame. The camera leans in (0.6 - 2.4) and back (8.0 - 9.8).
///
/// A pose is 12 numbers: faders 0..3 (0..1 of their travel), knobs 4..7 (0..1 of their sweep),
/// mutes 8..11 (0 live, 1 muted). Ported from MixingDeskFaderMotion.swift.
abstract final class MixerMotion {
  static const loop = 10.0;
  static const poseN = 12;
  static const channels = 4;

  // MARK: the scene

  static const V3 deckOrigin = (x: 0, y: .032, z: .099288);
  static const deckSlope = .119429;
  static const List<V3> faderBase = [
    (x: -.096, y: 0, z: -.034),
    (x: -.036, y: 0, z: -.034),
    (x: .024, y: 0, z: -.034),
    (x: .084, y: 0, z: -.034),
  ];
  static const travel = .082;
  static const capY = .011;
  static const List<V3> mutePos = [
    (x: -.09, y: 0, z: -.142),
    (x: -.03, y: 0, z: -.142),
    (x: .03, y: 0, z: -.142),
    (x: .09, y: 0, z: -.142),
  ];
  static const muteTravel = .0022;
  static const List<V3> knobPos = [
    (x: -.09, y: 0, z: -.173),
    (x: -.03, y: 0, z: -.173),
    (x: .03, y: 0, z: -.173),
    (x: .09, y: 0, z: -.173),
  ];
  static const knobZeroDeg = 135.0;
  static const knobSpanDeg = 270.0;
  static const leds = 8;
  static const V3 ledGreen = (x: .1046, y: .8228, z: .2384);
  static const V3 ledAmber = (x: 1.0, y: .4564, z: .0452);
  static const V3 ledRed = (x: 1.0, y: .0802, z: .0513);
  static const ledOn = 5.0;
  static const V3 lampRGB = (x: .5776, y: 1.0, z: .3515);
  static const lampOn = 3.2;

  /// Camera: it orbits the target at [dist] (az + = to the viewer's right). frameW x frameH metres
  /// stay in frame.
  static const V3 target = (x: 0, y: .09, z: 0);
  static const dist = .78;
  static const azRest = -8.0;
  static const elRest = 68.0;
  static const azLean = -3.0;
  static const elLean = 64.0;
  static const zoomLean = .02;
  static const frameW = .35;
  static const frameH = .2;
  static const near = .04;
  static const far = 30.0;

  /// Lights (Filament's directions).
  static const V3 keyDirection = (x: -.35, y: -.85, z: -.4);
  static const V3 fillDirection = (x: .7, y: -.4, z: -.55);

  // MARK: palette and copy (a dark studio)

  static const backdrop = 0x24211E;
  static const panel = 0x1B1A19;
  static const card = 0x262523;
  static const ink = 0xF3F0EA;
  static const mute = 0x9D9890;
  static const rec = 0xFF5A4A;
  static const channelColours = [0xFF7A59, 0xF5C04A, 0x4FC3B0, 0xA68BFF];

  static const app = 'Booth';
  static const studio = 'Studio B · Live';
  static const episode = 'Episode 42';
  static const names = ['Host', 'Guest', 'Music', 'SFX'];
  static const presetNames = ['Intro', 'Interview', 'Outro'];

  // MARK: the film

  /// Intro, Interview, Outro: faders, knobs, mutes.
  static const presets = <List<double>>[
    [.62, .62, .82, .5, .55, .5, .45, .4, 0, 0, 0, 0],
    [.75, .72, .24, .36, .62, .6, .35, .42, 0, 0, 0, 1],
    [.55, .55, .88, .6, .5, .5, .6, .5, 0, 0, 0, 0],
  ];

  /// The film's rides: channel, to, start, end.
  static const rides = <({int c, double to, double a, double b})>[
    (c: 2, to: .4, a: .95, b: 1.95),
    (c: 0, to: .75, a: 2.35, b: 3.25),
  ];
  static const muteTapChannel = 3;
  static const muteTapAt = 3.9;
  static const recalls = <({int preset, double at})>[
    (preset: 1, at: 5.0),
    (preset: 0, at: 7.4),
  ];
  static const glide = 1.1;
  static const stagger = .07;
  static const muteMove = .16;
  static const lean = (.6, 2.4, 8.0, 9.8);

  /// The fader law: travel (0..1) to dB, piecewise linear; 0 dB sits at [snapV].
  static const vTab = <double>[0, .125, .25, .375, .5, .625, .75, .875, 1.0];
  static const dbTab = <double>[-60, -40, -30, -20, -10, -5, 0, 5, 10];
  static const snapV = .75;
  static const snapZone = .03;
  static const overpull = .035;

  static const signalDb = <double>[0, -2, -6, -4];
  static const meterFloor = -42.0;
  static const meterSpan = 48.0;
  static const hits = [1.4, 4.6, 6.9, 8.3];
  static const hitDecay = .35;

  /// Reduced motion's meters: the signal at this moment, and its mix (Interview).
  static const stillT = 2.6;
  static const reducedPreset = 1;

  /// The REC light breathes this many times a loop.
  static const recBreaths = 3.0;

  // MARK: helpers

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double seg(double t, double a, double b) => clamp01((t - a) / (b - a));
  static double lerp(double a, double b, double k) => a + (b - a) * k;
  static double smooth(double x) => x * x * (3 - 2 * x);
  static double easeInOut(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// The film's pose at t, written into [out] (12 numbers).
  static void filmPose(double t, List<double> out) {
    final p0 = presets[0];
    for (var i = 0; i < poseN; i++) {
      out[i] = p0[i];
    }
    for (final r in rides) {
      out[r.c] = lerp(out[r.c], r.to, easeInOut(seg(t, r.a, r.b)));
    }
    const mi = 8 + muteTapChannel;
    out[mi] = lerp(out[mi], 1, smooth(seg(t, muteTapAt, muteTapAt + muteMove)));
    for (final r in recalls) {
      final p = presets[r.preset];
      for (var c = 0; c < channels; c++) {
        final k = easeInOut(
          seg(t, r.at + c * stagger, r.at + c * stagger + glide),
        );
        out[c] = lerp(out[c], p[c], k);
        out[4 + c] = lerp(out[4 + c], p[4 + c], k);
        out[8 + c] = lerp(
          out[8 + c],
          p[8 + c],
          smooth(seg(t, r.at + .1, r.at + .1 + muteMove)),
        );
      }
    }
  }

  /// The preset the film's segmented control shows.
  static int filmPreset(double t) {
    var p = 0;
    for (final r in recalls) {
      if (t >= r.at) p = r.preset;
    }
    return p;
  }

  /// The film's finger on the desk: opacity, pressed, channel, and whether it taps a mute button.
  static ({double opacity, double pressed, int channel, bool mute}) deskGhost(
    double t,
  ) {
    for (final r in rides) {
      if (t < r.a - .35 || t > r.b + .35) continue;
      return (
        opacity:
            seg(t, r.a - .32, r.a - .08) * (1 - seg(t, r.b + .1, r.b + .32)),
        pressed: seg(t, r.a - .08, r.a) * (1 - seg(t, r.b, r.b + .12)),
        channel: r.c,
        mute: false,
      );
    }
    const at = muteTapAt;
    if (t > at - .35 && t < at + .35) {
      return (
        opacity: seg(t, at - .32, at - .1) * (1 - seg(t, at + .1, at + .32)),
        pressed: seg(t, at - .1, at) * (1 - seg(t, at + .04, at + .18)),
        channel: muteTapChannel,
        mute: true,
      );
    }
    return (opacity: 0, pressed: 0, channel: 0, mute: false);
  }

  /// The film's finger on the presets: opacity, pressed, preset.
  static ({double opacity, double pressed, int preset}) presetGhost(double t) {
    var best = 0;
    var d = 1e9;
    for (var k = 0; k < recalls.length; k++) {
      if ((t - recalls[k].at).abs() < d) {
        d = (t - recalls[k].at).abs();
        best = k;
      }
    }
    final at = recalls[best].at;
    return (
      opacity: seg(t, at - .32, at - .1) * (1 - seg(t, at + .1, at + .32)),
      pressed: seg(t, at - .1, at) * (1 - seg(t, at + .04, at + .18)),
      preset: recalls[best].preset,
    );
  }

  /// The segmented control's thumb (0..2) in the film: one closed-form spring step per change.
  static double filmThumb(double t) {
    var pos = 0.0;
    var prev = 0;
    for (final r in recalls) {
      if (t >= r.at) pos += (r.preset - prev) * (1 - thumbSpring(t - r.at));
      prev = r.preset;
    }
    // the last recall's step must have settled by the loop's end
    return pos;
  }

  /// What is left of a unit step of the segmented control's thumb [s] seconds after it began.
  static double thumbSpring(double s) {
    if (s <= 0) return 1;
    if (s > 1.5) return 0;
    // SwiftUI's default spring (response 0.55 s, damping 0.825) for the system control's thumb
    const w0 = 2 * math.pi / .55, z = .825;
    final w1 = w0 * math.sqrt(1 - z * z);
    return math.exp(-z * w0 * s) *
        (math.cos(w1 * s) + z * w0 / w1 * math.sin(w1 * s));
  }

  // MARK: sound

  static double faderDb(double v) {
    if (v <= 0) return dbTab[0];
    for (var i = 0; i < vTab.length - 1; i++) {
      if (v <= vTab[i + 1])
        return lerp(
          dbTab[i],
          dbTab[i + 1],
          (v - vTab[i]) / (vTab[i + 1] - vTab[i]),
        );
    }
    return dbTab.last;
  }

  /// What the panel says for a channel.
  static String dbLabel(double v, double muted) {
    if (muted > .5) return 'Muted';
    if (v < .01) return '−∞ dB';
    final r = (faderDb(v) * 10 + .5).floorToDouble() / 10;
    if (r == 0) return '0.0 dB';
    return '${r > 0 ? '+' : '−'}${r.abs().toStringAsFixed(1)} dB';
  }

  /// Channel c's signal (0..1) at signal time s.
  static double signalAt(int c, double s) {
    const w = 2 * math.pi / loop;
    final cd = c.toDouble();
    if (c <= 1) {
      final turn = .5 + .5 * math.sin(w * 2 * s);
      final mine = c == 0 ? turn : 1 - turn;
      final syll =
          .5 +
          .3 * math.sin(w * (37 + 6 * cd) * s + cd * 1.7) +
          .2 * math.sin(w * (61 + 4 * cd) * s + cd * .6);
      return (.25 + .75 * mine) * syll;
    }
    if (c == 2) {
      final beat = .5 + .5 * math.cos(w * 20 * s);
      return .55 + .33 * beat * beat * beat * beat + .1 * math.sin(w * 7 * s);
    }
    var e = .08;
    for (final h in hits) {
      final d = (s - h + loop) % loop;
      e = math.max(e, math.exp(-d / hitDecay));
    }
    return e;
  }

  /// Channel c's meter (0..1 of its LEDs) for its fader, knob and mute.
  static double meterAt(
    int c,
    double s, {
    required double fader,
    required double knob,
    required double mute,
  }) {
    final db =
        -40 +
        40 * signalAt(c, s) +
        signalDb[c] +
        faderDb(fader) +
        (knob - .5) * 12;
    return clamp01((db - meterFloor) / meterSpan) * (1 - mute);
  }

  static double ledAt(double level, int i) => clamp01(level * leds - i);

  /// A knob's turn (rad, about the deck's up axis) for its value.
  static double knobRad(double k) =>
      (knobZeroDeg - k * knobSpanDeg) * math.pi / 180;

  // MARK: a finger on a fader

  /// The 0 dB detent: inside snapZone the cap is drawn towards snapV.
  static double magnet(double v) {
    final d = v - snapV;
    final m = d.abs();
    if (m >= snapZone) return v;
    return snapV + d * (m / snapZone) * (m / snapZone);
  }

  /// A dragged fader's value: rubber-banded past either end, then the detent.
  static double faderFromDrag(double raw) {
    if (raw > 1) {
      final o = raw - 1;
      return 1 + o * overpull / (o + overpull);
    }
    if (raw < 0) {
      final o = -raw;
      return -(o * overpull / (o + overpull));
    }
    return magnet(raw);
  }

  // MARK: camera and projection

  /// How far the camera leans in, 0..1.
  static double leanAt(double t) =>
      smooth(seg(t, lean.$1, lean.$2)) * (1 - smooth(seg(t, lean.$3, lean.$4)));

  /// tan(half the vertical field of view) that keeps frameW x frameH in a stage of this aspect.
  static double tanHalfFovY(double aspect) =>
      math.max(frameH / 2, frameW / 2 / aspect) / dist;

  /// The camera's eye for a lean k. It looks at [target].
  static V3 eye(double k) {
    final az = lerp(azRest, azLean, k) * math.pi / 180;
    final el = lerp(elRest, elLean, k) * math.pi / 180;
    final d = dist * (1 - zoomLean * k);
    return (
      x: target.x + d * math.cos(el) * math.sin(az),
      y: target.y + d * math.sin(el),
      z: target.z + d * math.cos(el) * math.cos(az),
    );
  }

  /// A point in the deck's frame to world space.
  static V3 deckToWorld(V3 p) {
    final c = math.cos(deckSlope), s = math.sin(deckSlope);
    return (
      x: deckOrigin.x + p.x,
      y: deckOrigin.y + p.y * c - p.z * s,
      z: deckOrigin.z + p.y * s + p.z * c,
    );
  }

  /// A world point to stage points (y down) for a lean k.
  static Offset project(V3 p, double k, double width, double height) {
    final e = eye(k);
    var fx = target.x - e.x, fy = target.y - e.y, fz = target.z - e.z;
    final fl = math.sqrt(fx * fx + fy * fy + fz * fz);
    fx /= fl;
    fy /= fl;
    fz /= fl;
    var rx = -fz, rz = fx;
    final rl = math.sqrt(rx * rx + rz * rz);
    rx /= rl;
    rz /= rl;
    final ux = -rz * fy, uy = rz * fx - rx * fz, uz = rx * fy;
    final dx = p.x - e.x, dy = p.y - e.y, dz = p.z - e.z;
    final depth = dx * fx + dy * fy + dz * fz;
    final aspect = width / height;
    final tanY = tanHalfFovY(aspect);
    final ndcX = (dx * rx + dz * rz) / (depth * tanY * aspect);
    final ndcY = (dx * ux + dy * uy + dz * uz) / (depth * tanY);
    return Offset((ndcX * .5 + .5) * width, (.5 - ndcY * .5) * height);
  }

  /// Fader c's grip on screen at travel v.
  static Offset capOnScreen(
    int c,
    double v,
    double k,
    double width,
    double height,
  ) {
    final b = faderBase[c];
    return project(
      deckToWorld((x: b.x, y: capY, z: b.z - v * travel)),
      k,
      width,
      height,
    );
  }

  /// Mute button c on screen.
  static Offset muteOnScreen(int c, double k, double width, double height) {
    final m = mutePos[c];
    return project(deckToWorld((x: m.x, y: .005, z: m.z)), k, width, height);
  }
}
