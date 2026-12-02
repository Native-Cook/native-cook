import 'dart:math' as math;
import 'dart:typed_data';

// PrismaticGameProfileGeometry.swift: pure geometry and the 10 s showcase. Every actor, the
// card material and hit testing read these functions.

class PgRect {
  PgRect(this.x, this.y, this.width, this.height, [this.radius = 0]);
  double x, y, width, height, radius;
  double get midX => x + width / 2;
  double get midY => y + height / 2;
  double get right => x + width;
  double get bottom => y + height;
  bool contains(double px, double py, [double margin = 0]) =>
      px >= x - margin &&
      px <= right + margin &&
      py >= y - margin &&
      py <= bottom + margin;
}

class PgOrigin {
  const PgOrigin(this.x, this.y, this.size);
  final double x, y, size;
}

class PgLight {
  const PgLight([this.material = -1, this.phase = 0, this.power = 0]);
  final int material;
  final double phase, power;
}

class PgFrame {
  PgFrame({
    this.rail = 1,
    this.time = 0,
    this.light = const PgLight(),
    this.panel = 0,
    this.kind = 0,
    this.reduced = false,
    this.active = true,
  });
  double rail, time, panel;
  PgLight light;
  int kind;
  bool reduced, active;
  PgFrame copy() => PgFrame(
    rail: rail,
    time: time,
    light: light,
    panel: panel,
    kind: kind,
    reduced: reduced,
    active: active,
  );
}

class PgFormation {
  const PgFormation(
    this.body,
    this.portrait,
    this.name,
    this.handle,
    this.skills,
    this.score,
    this.seal,
    this.curl,
  );
  final double body, portrait, name, handle, skills, score, seal, curl;
}

class PgSource {
  double fontScale = 1;
  PgOrigin avatar = const PgOrigin(68, 202, 88);
  PgRect name = PgRect(128, 186, 241, 32);
  PgRect handle = PgRect(128, 222, 241, 20);
  PgRect balances = PgRect(24, 262, 345, 56, 20);
  bool balanceStacked = false;
  double balanceIcon = 32;
  double whiteTop = 190;
  PgRect collection = PgRect(24, 344, 345, 24);
  PgRect statistics = PgRect(251, 334, 118, 44, 16);
  PgOrigin rail = const PgOrigin(196.5, 468, 164);
  double railTop = 386, pitch = 146, sideShrink = 68;
  PgRect skills = PgRect(130.5, 556, 132, 20);
  PgRect score = PgRect(130.5, 576, 132, 32);
  double arrowsY = 560, separatorY = 610;
  PgRect last = PgRect(24, 627, 345, 24);
  PgRect game = PgRect(24, 663, 345, 64);
  PgRect tabs = PgRect(24, 746, 345, 72);
  double overflow = 0;
}

class PgGlyph {
  PgGlyph(this.width, this.height, this.x, this.y, this.scale);
  double width, height, x, y, scale;
}

class PgIdentity {
  double avatarY = 298,
      avatarScale = 2.05,
      portraitTop = 163,
      portraitHeight = 270;
  PgGlyph name = PgGlyph(120, 38, 130.5, 469.9, 1.1);
  PgGlyph handle = PgGlyph(99, 18, 117.96, 504.52, 1.08);
  PgGlyph skills = PgGlyph(30, 17, 81.75, 564.775, 1.15);
  PgGlyph score = PgGlyph(49, 26, 113.5, 604.55, 2);
  double sealX = 286.5, sealScale = 1.05, headingTop = 109;
  PgGlyph glyph(String key) => switch (key) {
    'name' => name,
    'handle' => handle,
    'skills' => skills,
    _ => score,
  };
}

class PgPose {
  const PgPose(this.x, this.y, this.scale, this.bounds);
  final double x, y, scale;
  final PgRect bounds;
}

abstract final class PrismaticGeometry {
  static const double loop = 10;

  static double clamp(double x, [double lo = 0, double hi = 1]) =>
      math.max(lo, math.min(hi, x));
  static double mix(double a, double b, double t) => a + (b - a) * t;
  static double smooth(double x) {
    final t = clamp(x);
    return t * t * (3 - 2 * t);
  }

  static double step(double p, double a, double b) => smooth((p - a) / (b - a));

  /// The same cubic-bezier as the approved Expo engine (bisection on x).
  static double bezier(double x0, double x1, double y1, double x2, double y2) {
    final x = clamp(x0);
    if (x == 0 || x == 1) return x;
    double value(double t, double a, double b) =>
        3 * (1 - t) * (1 - t) * t * a + 3 * (1 - t) * t * t * b + t * t * t;
    var lo = 0.0, hi = 1.0;
    for (var i = 0; i < 30; i++) {
      final t = (lo + hi) / 2;
      if (value(t, x1, x2) < x) {
        lo = t;
      } else {
        hi = t;
      }
    }
    return value((lo + hi) / 2, y1, y2);
  }

  static double formEase(double x) => bezier(x, .77, 0, .175, 1);
  static double contentEase(double x) => bezier(x, .23, 1, .32, 1);

  static PgFormation formation(double progress, [bool reduced = false]) {
    final p = clamp(progress);
    if (reduced) {
      final e = p > 0 ? 1.0 : 0.0;
      return PgFormation(e, e, e, e, e, e, e, 0);
    }
    final r = 1 - step(p, 0, .8);
    return PgFormation(
      1 - r * r * r,
      step(p, .18, .82),
      step(p, .24, .88),
      step(p, .28, .9),
      step(p, .3, .94),
      step(p, .34, .96),
      step(p, .08, .97),
      step(p, 0, .14) * (1 - step(p, .7, .97)),
    );
  }

  static PgRect surface(double p, PgOrigin origin, [bool reduced = false]) {
    final t = formation(p, reduced).body, size = math.max(1.0, origin.size);
    return PgRect(
      mix(origin.x - size / 2, 36.5, t),
      mix(origin.y - size / 2, 85, t),
      mix(size, 320, t),
      mix(size, 590, t),
      mix(size / 2, 34, t),
    );
  }

  static PgOrigin sourceBadge(double q, int index, PgSource g) {
    final d = math.min(1.0, (index - q).abs());
    return PgOrigin(
      g.rail.x + g.pitch * (index - q),
      g.rail.y,
      g.rail.size - g.sideShrink * d,
    );
  }

  static PgRect avatar(double p, bool reduced, PgSource g, PgIdentity l) {
    final e = p > 0 ? 1.0 : 0.0;
    final x = reduced ? e : step(p, .3, .56),
        y = reduced ? e : step(p, .3, .8),
        z = reduced ? e : step(p, .43, .8);
    final cx = mix(g.avatar.x, 196.5, x),
        cy = mix(g.avatar.y, l.avatarY, y),
        s = mix((g.avatar.size + 6) / 140, l.avatarScale, z);
    return PgRect(cx - 59 * s, cy - 61 * s, 118 * s, 124 * s);
  }

  static double sourcePortraitOpacity(double p, bool reduced) =>
      reduced ? (p > 0 ? 0 : 1) : 1 - step(p, .37, .46);

  static PgPose identityPose(
    String key,
    double p,
    bool reduced,
    PgSource g,
    PgIdentity l,
  ) {
    final f = formation(p, reduced), target = l.glyph(key);
    final PgRect start;
    final double phase, startScale;
    switch (key) {
      case 'name':
        start = g.name;
        phase = f.name;
        startScale = 30 / 32;
      case 'handle':
        start = g.handle;
        phase = f.name;
        startScale = 14 / 13;
      case 'skills':
        start = g.skills;
        phase = f.skills;
        startScale = 14 / 13;
      default:
        start = g.score;
        phase = f.score;
        startScale = 27 / 20;
    }
    final paired = key == 'name' || key == 'handle';
    final e = p > 0 ? 1.0 : 0.0;
    final sourceX = paired ? start.x + target.width * startScale / 2 : 196.5;
    final vertical = paired ? (reduced ? e : step(p, .18, .43)) : phase;
    final footer = step(p, .08, .20);
    final horizontal = paired
        ? 1 - math.pow(1 - vertical, 2).toDouble()
        : (reduced ? e : 1 - math.pow(1 - footer, 3).toDouble());
    final scale = mix(startScale, target.scale, phase);
    final left = mix(
      sourceX - target.width * startScale / 2,
      target.x - target.width * target.scale / 2,
      horizontal,
    );
    final x = left + target.width * scale / 2,
        y = mix(start.midY, target.y, vertical);
    return PgPose(
      x,
      y,
      scale,
      PgRect(
        x - target.width * scale / 2,
        y - target.height * scale / 2,
        target.width * scale,
        target.height * scale,
      ),
    );
  }

  static PgRect island(double p, bool reduced, PgSource g, PgIdentity l) {
    final a = avatar(p, reduced, g, l),
        s = a.width / 118,
        r = s / l.avatarScale,
        x = a.x + 59 * s,
        y = a.y + 61 * s;
    return PgRect(
      x + (54.5 - 196.5) * r,
      y + (l.portraitTop - l.avatarY) * r,
      284 * r,
      l.portraitHeight * r,
      28 * r,
    );
  }

  static PgRect avoidance(double p, bool reduced, PgSource g, PgIdentity l) {
    final rects = [
      avatar(p, reduced, g, l),
      island(p, reduced, g, l),
      identityPose('name', p, reduced, g, l).bounds,
      identityPose('handle', p, reduced, g, l).bounds,
    ];
    var x = double.infinity,
        y = double.infinity,
        r = -double.infinity,
        b = -double.infinity;
    for (final rect in rects) {
      x = math.min(x, rect.x);
      y = math.min(y, rect.y);
      r = math.max(r, rect.right);
      b = math.max(b, rect.bottom);
    }
    return PgRect(x, y, r - x, b - y);
  }

  static double coverage(PgRect b, PgRect r) {
    final radius = math.max(
      0.0,
      math.min(b.radius, math.min(b.width / 2, b.height / 2)),
    );
    var outside = -100000.0;
    for (final x in [r.x, r.x + r.width]) {
      for (final y in [r.y, r.y + r.height]) {
        final qx = (x - b.midX).abs() - (b.width / 2 - radius),
            qy = (y - b.midY).abs() - (b.height / 2 - radius);
        final d =
            math.sqrt(
              math.pow(math.max(qx, 0.0), 2) + math.pow(math.max(qy, 0.0), 2),
            ) +
            math.min(math.max(qx, qy), 0.0) -
            radius;
        outside = math.max(outside, d);
      }
    }
    return smooth((-outside - 6) / 8);
  }

  static (double, double, double) sealChannels(double p, bool reduced) {
    if (reduced) {
      final e = p > 0 ? 1.0 : 0.0;
      return (e, e, e);
    }
    return (step(p, .1, .3), step(p, .08, .32), step(p, .08, .32));
  }

  static double sealLift(double p, bool reduced) =>
      reduced ? 0 : 12 * step(p, .1, .28) * (1 - step(p, .8, .97));

  static double catchStrength(double seconds) {
    final age = seconds - 5.8;
    if (age <= 0 || age >= .35) return 0;
    return age <= .09
        ? contentEase(age / .09)
        : 1 - contentEase((age - .09) / .26);
  }

  static double content(double seconds, bool reduced) => reduced
      ? 0
      : contentEase((seconds - 5.8) / .09) *
            (1 - contentEase((seconds - 7.51) / .09));

  static (double, double) tilt(double seconds) {
    final e = step(seconds, 5.8, 6.1) * (1 - step(seconds, 7.25, 7.6));
    return (
      math.sin((seconds - 5.8) * 3.4) * 4.5 * e,
      math.sin((seconds - 5.8) * 4.1) * 6 * e,
    );
  }

  static PgLight underFinger(
    double rail,
    double origin, [
    PgLight initial = const PgLight(),
  ]) {
    final nearest = clamp(rail.roundToDouble(), 0, 2).toInt();
    final offset = rail - nearest,
        e = smooth((rail - origin).abs() / .12),
        focus = 1 - smooth(offset.abs() / .5);
    final phase = clamp(
      .5 + offset * .72 + clamp((rail - origin) * .15, -.15, .15),
      .12,
      .88,
    );
    final carry = initial.material == nearest ? initial : const PgLight();
    return PgLight(
      nearest,
      mix(carry.phase, phase, e),
      mix(carry.power, .34 * focus, e),
    );
  }

  static PgLight finiteLight(
    int index,
    double age,
    double duration, [
    PgLight carry = const PgLight(),
  ]) {
    final t = clamp(age / duration),
        h = smooth(age / .12),
        power = smooth(t / .18) * (1 - smooth((t - .57) / .43));
    return PgLight(
      index,
      carry.power <= 0 ? t : mix(carry.phase, t, h),
      carry.power <= 0 ? power : mix(carry.power, power, h),
    );
  }

  /// The deterministic 10 s showcase (PrismaticGameProfileGeometry.gallery).
  static PgFrame gallery(double seconds, [bool reduced = false]) {
    if (reduced) return PgFrame(reduced: true, active: false);
    final t = clamp(seconds, 0, 10);
    final f = PgFrame(time: t);
    var moving = -1;
    var pulse = -1.0, duration = 1.0, origin = 1.0;
    var material = -1;
    if (t >= .6 && t < 1) {
      f.rail = 1 - smooth((t - .6) / .4);
      moving = 1;
    } else if (t >= 1 && t < 2) {
      f.rail = 0;
      material = 0;
      pulse = t - 1;
    } else if (t >= 2 && t < 2.4) {
      f.rail = smooth((t - 2) / .4);
      moving = 0;
    } else if (t >= 2.4 && t < 3.4) {
      material = 1;
      pulse = t - 2.4;
      origin = 0;
    } else if (t >= 3.4 && t < 3.8) {
      f.rail = 1 + smooth((t - 3.4) / .4);
      moving = 1;
    } else if (t >= 3.8 && t < 4.9) {
      f.rail = 2;
      material = 2;
      pulse = t - 3.8;
      duration = 1.1;
    } else if (t >= 4.9 && t < 5.2) {
      f.rail = 2 - smooth((t - 4.9) / .3);
    } else if (t >= 5.2 && t < 5.8) {
      f.kind = 1;
      f.panel = formEase((t - 5.2) / .6);
    } else if (t >= 5.8 && t < 7.6) {
      f.kind = 1;
      f.panel = 1;
    } else if (t >= 7.6 && t < 8.4) {
      f.kind = 1;
      f.panel = 1 - formEase((t - 7.6) / .8);
    }
    if (moving >= 0) {
      f.light = underFinger(f.rail, moving.toDouble());
    } else if (pulse >= 0) {
      f.light = finiteLight(
        material,
        pulse,
        duration,
        underFinger(f.rail, origin),
      );
    } else {
      f.light = const PgLight();
    }
    return f;
  }

  /// CATransform3D of the lifted card (row vectors), written into [out] as Flutter's column-major storage.
  static Float64List matrix(
    double progress,
    double tiltX,
    double tiltY,
    bool reduced,
    Float64List out,
  ) {
    final p = reduced ? 0.0 : clamp(progress),
        lift = 96 * p,
        s = 1 - lift / 1000;
    final x = tiltX * p * math.pi / 180,
        y = tiltY * p * math.pi / 180,
        z = -1.25 * p * math.pi / 180;
    final cx = math.cos(x),
        sx = math.sin(x),
        cy = math.cos(y),
        sy = math.sin(y),
        cz = math.cos(z),
        sz = math.sin(z);
    final a = cy * cz,
        b = -cy * sz,
        c = sy,
        d = cx * sz + sx * sy * cz,
        e = cx * cz - sx * sy * sz,
        f = -sx * cy;
    final g = sx * sz - cx * sy * cz, h = sx * cz + cx * sy * sz, i = cx * cy;
    // CA m11 m12 m13 m14 / m21 ... maps one to one onto Matrix4's column-major storage.
    out[0] = s * a;
    out[1] = s * d;
    out[2] = s * g;
    out[3] = -s * g / 1000;
    out[4] = s * b;
    out[5] = s * e;
    out[6] = s * h;
    out[7] = -s * h / 1000;
    out[8] = s * c;
    out[9] = s * f;
    out[10] = s * i;
    out[11] = -s * i / 1000;
    out[12] = 0;
    out[13] = 0;
    out[14] = lift;
    out[15] = s;
    return out;
  }

  static double _ceil4(double n) => (n / 4).ceilToDouble() * 4;

  /// The profile's layout at a font scale; [measures] are measured label sizes in points.
  static PgSource source(
    double fontScale, [
    Map<String, double> measures = const {},
  ]) {
    final g = PgSource()..fontScale = fontScale;
    double m(String key, double base) => measures[key] ?? base * fontScale;
    var badge = 164.0, group = 16.0;
    void apply() {
      final nh = m('nameHeight', 32),
          hh = m('handleHeight', 20),
          sh = m('skillsHeight', 20),
          score = m('scoreHeight', 32);
      g.name.y = 186 - math.min(28.0, math.max(0.0, nh - 32));
      g.name.height = nh;
      g.handle.y = g.name.y + nh + 4;
      g.handle.height = hh;
      g.whiteTop = 190 - (186 - g.name.y);
      g.balances.y = math.max(246.0, g.handle.y + hh + 4) + 16;
      g.balanceStacked = m('balanceWidth', 73) + 40 > 148;
      g.balanceIcon = g.balanceStacked ? 28 : 32;
      g.balances.height = math.max(
        56.0,
        _ceil4((g.balanceStacked ? 32 : 0) + m('balanceHeight', 24) + 16),
      );
      final top = g.balances.y + g.balances.height + group;
      g.statistics.height = math.max(
        44.0,
        _ceil4(m('statisticsHeight', 18) + 16),
      );
      g.statistics.width = math.max(
        118.0,
        _ceil4(m('statisticsWidth', 58) + 58),
      );
      g.statistics.x = 369 - g.statistics.width;
      final headingHeight = math.max(
        math.max(44.0, g.statistics.height),
        m('sectionHeight', 24),
      );
      g.collection.y = top + (headingHeight - m('sectionHeight', 24)) / 2;
      g.collection.height = m('sectionHeight', 24);
      g.statistics.y = top + (headingHeight - g.statistics.height) / 2;
      g.railTop = top + headingHeight + 8;
      g.rail = PgOrigin(196.5, g.railTop + badge / 2, badge);
      g.sideShrink = badge - 96;
      final caption = g.railTop + badge + 4,
          captionHeight = math.max(56.0, sh + score + 4);
      g.skills.y = caption + (captionHeight - sh - score) / 2;
      g.skills.height = sh;
      g.score.y = g.skills.y + sh;
      g.score.height = score;
      g.arrowsY = caption + (captionHeight - 44) / 2;
      g.separatorY = caption + captionHeight;
      g.last.y = g.separatorY + 17;
      g.last.height = m('lastHeight', 24);
      g.game.y = g.last.y + g.last.height + 12;
      g.game.height = math.max(
        math.max(64.0, m('gameCopyHeight', 44)),
        m('playHeight', 20) + 24,
      );
      g.tabs.height = math.max(72.0, _ceil4(36 + m('tabHeight', 16) + 16));
      g.tabs.y = 818 - g.tabs.height;
      g.overflow = math.max(0.0, g.game.y + g.game.height + 16 - g.tabs.y);
    }

    apply();
    if (g.overflow > 0) {
      badge -= math.min(68.0, _ceil4(g.overflow));
      apply();
    }
    if (g.overflow > 0) {
      group = 8;
      apply();
    }
    return g;
  }
}
