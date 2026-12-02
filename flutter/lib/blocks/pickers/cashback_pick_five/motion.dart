import 'dart:math' as math;
import 'dart:typed_data';

// Exact event replay and analytic spring from the Swift `CashbackPickFiveMotion` (cpf-motion.ts).
// Coordinates are the original 736 px drawing (`CashbackPickFiveTheme`).

class CpfCategory {
  const CpfCategory(this.pct, this.name, this.icon, this.color, [this.sub]);
  final String pct, name;
  final String? sub;
  final int icon, color;
}

abstract final class CpfTheme {
  static const double refW = 402, refH = 874, pinW = 736;
  static const maxPicks = 5;

  // Colours.
  static const bg = 0xEFF2FB, ink = 0x10131C, grey = 0x8A8E9C, card = 0xFFFFFF;
  static const bannerA = 0xDCCEFF, bannerB = 0xF6F0FF, chip = 0xDCD3FA;
  static const box = 0xE6E8EF,
      boxOn = 0x3E414D,
      pay = 0xEF6155,
      purple = 0x8528FF;
  static const button = 0x1F222B, disabled = 0xC9CCD6;
  static const disabledText = 0xF2F3F7, fine = 0x9DA1AE, panel = 0xFFFFFF;

  static const cats = [
    CpfCategory('2%', 'All purchases', 0, 0xE9B8F2),
    CpfCategory('10%', 'Cafés, bars and restaurants', 1, 0xF9AE1F),
    CpfCategory('3%', 'Supermarkets', 2, 0xF2B232),
    CpfCategory('10%', 'Clothes and shoes', 3, 0xCC7ACE),
    CpfCategory(
      '10%',
      'Rideo Taxi',
      4,
      0xFFD60A,
      'Cashback on rides in every fare',
    ),
    CpfCategory(
      '30%',
      'Reelhouse',
      5,
      0x16161A,
      'Tickets in the app or on the site',
    ),
    CpfCategory('5%', 'Pharmacies', 6, 0x3CC48A),
    CpfCategory('7%', 'Beauty', 7, 0xF7849E),
    CpfCategory('4%', 'Fuel', 8, 0x4E8CF5),
  ];

  // Copy.
  static const brand = 'ORBIT PLUS';
  static const title = ['Choose 5 of 9 categories', 'for June'];
  static const banner = '100 000 Plus points',
      bannerSub = 'Raffle on June 30. Join in?';
  static const section = 'With your card', payCopy = 'Pay';
  static const connect = [
    'Connect Orbit Plus to start',
    'spending your points',
  ];
  static const choose = 'Choose';
  static const fineCopy = [
    r'14 days free, then $4.99 a month. By tapping the button you agree',
    'to the promotion terms and the Orbit Plus subscription terms',
  ];

  // Layout (pin pixels).
  static const backX = 64.0, backY = 172.0, logoX = 364.0, logoY = 168.0;
  static const titleX = 44.0, titleY = [288.0, 346.0];
  static const bannerX = 30.0,
      bannerY = 456.0,
      bannerW = 676.0,
      bannerH = 134.0;
  static const sectionY = 660.0;
  static const listX = 29.0,
      listY = 708.0,
      listW = 677.0,
      listTop = 774.0,
      pitch = 102.0;
  static const iconX = 91.0, iconR = 33.0, textX = 156.0, boxX = 654.0;
  static const disabledX = 44.0,
      disabledY = 1394.0,
      disabledW = 648.0,
      disabledH = 102.0;
  static const panelY = 1190.0, toggle = 1262.0;
  static const buttonX = 44.0,
      buttonY = 1326.0,
      buttonW = 648.0,
      buttonH = 102.0;
  static const fineY = [1462.0, 1486.0];
}

typedef _T = CpfTheme;

class CpfEvent {
  const CpfEvent(this.t, this.k, this.row, [this.v = 0]);

  /// When it happens; [k] 0 picks [row], 1 puts it back, 2 scrolls to [v].
  final double t;
  final int k, row;
  final double v;

  CpfEvent at(double time) => CpfEvent(time, k, row, v);
}

abstract final class CpfMotion {
  static const double loop = 9,
      resume = 2,
      fly = .5,
      never = -100,
      maxScroll = 420;
  static const double sparkleAt = 5;

  static const loopEvents = [
    CpfEvent(.6, 0, 0), CpfEvent(1.25, 0, 1), //
    CpfEvent(1.85, 0, 3), CpfEvent(2.45, 0, 2),
    CpfEvent(3.05, 0, 4), CpfEvent(3.55, 2, -1, 240),
    CpfEvent(4.45, 0, 6), CpfEvent(5.45, 2, -1),
    CpfEvent(6.1, 1, 4), CpfEvent(6.35, 1, 2),
    CpfEvent(6.6, 1, 3), CpfEvent(6.85, 1, 1),
    CpfEvent(7.1, 1, 0),
  ];

  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double mix(double a, double b, double p) => a + (b - a) * p;
  static double smooth(double x) {
    final p = clamp01(x);
    return p * p * (3 - 2 * p);
  }

  static double easeOut(double x) => 1 - math.pow(1 - clamp01(x), 3).toDouble();
  static double easeInOut(double x) {
    final p = clamp01(x);
    return p < .5 ? 4 * p * p * p : 1 - math.pow(-2 * p + 2, 3) / 2;
  }

  static double spring(double tau, double response, double damping) {
    if (tau <= 0) return 0;
    final w = 2 * math.pi / response;
    final zw = damping * w;
    final wd = w * math.sqrt(1 - damping * damping);
    return 1 -
        math.exp(-zw * tau) *
            (math.cos(wd * tau) + zw / wd * math.sin(wd * tau));
  }

  static double scrollOf(CpfState s, double now) =>
      mix(s.scrollFrom, s.scrollTo, easeInOut((now - s.scrollAt) / .7));

  /// The state after every event up to [now], written into [s] (no allocation).
  static void replay(List<CpfEvent> events, double now, CpfState s) {
    s.reset();
    for (final event in events) {
      if (event.t > now) break;
      if (event.k == 2) {
        s.scrollFrom = scrollOf(s, event.t);
        s.scrollTo = event.v;
        s.scrollAt = event.t;
        continue;
      }
      final row = event.row;
      if (event.k == 0) {
        if (s.slotOf[row] >= 0) continue;
        if (s.pickCount >= _T.maxPicks) {
          s.nopeAt = event.t;
          s.nopeRow = row;
          continue;
        }
        final slot = s.pickCount;
        s.picks[s.pickCount++] = row;
        s.slotOf[row] = slot;
        s.slotFrom[row] = slot;
        s.slotAt[row] = never;
        s.checked[row] = 1;
        s.checkAt[row] = event.t;
        s.addFlight(row, -1, slot, event.t, 1);
        s.countFrom = s.pickCount - 1;
        s.countAt = event.t;
        if (s.pickCount == 1) {
          s.panelUp = true;
          s.panelAt = event.t;
        }
      } else {
        final slot = s.slotOf[row];
        if (slot < 0) continue;
        for (var k = slot; k < s.pickCount - 1; k++) {
          s.picks[k] = s.picks[k + 1];
        }
        s.pickCount--;
        s.slotOf[row] = -1;
        s.checked[row] = 0;
        s.checkAt[row] = event.t;
        s.addFlight(row, slot, -1, event.t, -1);
        for (var k = slot; k < s.pickCount; k++) {
          final shifted = s.picks[k];
          s.slotFrom[shifted] = k + 1;
          s.slotOf[shifted] = k;
          s.slotAt[shifted] = event.t;
        }
        s.countFrom = s.pickCount + 1;
        s.countAt = event.t;
        if (s.pickCount == 0) {
          s.panelUp = false;
          s.panelAt = event.t + fly * .6;
        }
      }
    }
    // Keep only the flights still in the air (or just landed).
    var n = 0;
    for (var i = 0; i < s.flightCount; i++) {
      if (now - s.fAt[i] < fly + .35) {
        s.fRow[n] = s.fRow[i];
        s.fFrom[n] = s.fFrom[i];
        s.fTo[n] = s.fTo[i];
        s.fDir[n] = s.fDir[i];
        s.fAt[n] = s.fAt[i];
        n++;
      }
    }
    s.flightCount = n;
  }

  static void frameAt(double t, CpfFrame f) {
    replay(loopEvents, t, f.state);
    f
      ..amb = t
      ..now = t
      ..scroll = scrollOf(f.state, t)
      ..sparkle = t >= sparkleAt ? t - sparkleAt : -1;
  }

  // MARK: the driver (autoplay and the finger)

  static void takeOver(CpfDriver d, double now) {
    d.last = now;
    d.homing = 0;
    if (d.mode == 2) return;
    d.mode = 2;
    final k = now - d.t;
    d.events = [
      for (final e in loopEvents)
        if (e.t <= d.t) e.at(e.t + k),
    ];
    replay(d.events, now, d.scratch);
    d.scroll = scrollOf(d.scratch, now);
    d.v = 0;
    d.sparkleAt = d.t >= sparkleAt && d.t < sparkleAt + 1.2
        ? sparkleAt + k
        : never;
  }

  static void push(CpfDriver d, CpfEvent event) {
    d.events.add(event);
    if (d.events.length > 40) {
      final s = CpfState();
      replay(d.events, event.t - 3, s);
      final keep = [
        for (final e in d.events)
          if (e.t > event.t - 3) e,
      ];
      d.events = [
        for (var i = 0; i < s.pickCount; i++)
          CpfEvent(event.t - 3.5, 0, s.picks[i]),
        CpfEvent(event.t - 3.5, 2, -1, scrollOf(s, event.t - 3)),
        ...keep,
      ];
    }
  }

  /// One frame of the driver: [loopDt] runs the film's clock, [dt] the finger's.
  static void stepDriver(
    CpfDriver d,
    double loopDt,
    double dt,
    double now,
    bool auto, {
    bool still = false,
  }) {
    if (!still) d.amb = (d.amb + loopDt) % loop;
    if (d.mode == 0) {
      if (auto) {
        d.t = (d.t + loopDt) % loop;
        if (loop - d.t < 1e-9) d.t = 0;
      }
      return;
    }
    if (d.dragging == 0 && d.v.abs() > 1) {
      d.scroll = math.max(0, math.min(maxScroll, d.scroll + d.v * dt));
      d.v *= math.exp(-dt * 4);
      if (d.v.abs() < 5) d.v = 0;
    }
    if (!auto || d.dragging == 1 || now - d.last < resume) return;
    final s = d.scratch;
    replay(d.events, now, s);
    if (d.homing == 0) {
      d.homing = 1;
      // Every pick goes back, the last one first, a quarter second apart.
      for (var k = 0; k < s.pickCount; k++) {
        push(d, CpfEvent(now + k * .25, 1, s.picks[s.pickCount - 1 - k]));
      }
      if (d.scroll > .5) {
        push(d, CpfEvent(now - .75, 2, -1, d.scroll));
        push(d, CpfEvent(now, 2, -1));
      }
      final indexed = [
        for (var i = 0; i < d.events.length; i++) (i, d.events[i]),
      ];
      indexed.sort(
        (a, b) =>
            a.$2.t == b.$2.t ? a.$1.compareTo(b.$1) : a.$2.t.compareTo(b.$2.t),
      );
      d.events = [for (final e in indexed) e.$2];
      d.v = 0;
      return;
    }
    if (s.pickCount == 0 &&
        s.flightCount == 0 &&
        now - s.panelAt > .6 &&
        now - s.scrollAt > .8 &&
        now - s.nopeAt > .6) {
      d
        ..mode = 0
        ..t = 0
        ..events = []
        ..scroll = 0;
    }
  }

  static void frameOf(CpfDriver d, double now, CpfFrame f) {
    if (d.mode == 0) return frameAt(d.t, f);
    replay(d.events, now, f.state);
    final scripted = now - f.state.scrollAt < .7
        ? scrollOf(f.state, now)
        : d.scroll;
    if (now - f.state.scrollAt < .7) d.scroll = scripted;
    f
      ..amb = d.amb
      ..now = now
      ..scroll = scripted
      ..sparkle = now - d.sparkleAt < 1.6 ? now - d.sparkleAt : -1;
  }
}

/// The replayed state, in fixed arrays reused every frame.
class CpfState {
  static const _n = 9, _flights = 128;
  final picks = Int32List(_n);
  int pickCount = 0;
  final slotOf = Int32List(_n),
      slotFrom = Int32List(_n),
      checked = Uint8List(_n);
  final slotAt = Float64List(_n), checkAt = Float64List(_n);
  final fRow = Int32List(_flights),
      fFrom = Int32List(_flights),
      fTo = Int32List(_flights);
  final fDir = Int32List(_flights);
  final fAt = Float64List(_flights);
  int flightCount = 0;
  double nopeAt = CpfMotion.never,
      countAt = CpfMotion.never,
      panelAt = CpfMotion.never;
  int nopeRow = -1, countFrom = 0;
  bool panelUp = false;
  double scrollFrom = 0, scrollTo = 0, scrollAt = CpfMotion.never;

  void reset() {
    pickCount = 0;
    slotOf.fillRange(0, _n, -1);
    slotFrom.fillRange(0, _n, -1);
    checked.fillRange(0, _n, 0);
    slotAt.fillRange(0, _n, CpfMotion.never);
    checkAt.fillRange(0, _n, CpfMotion.never);
    flightCount = 0;
    nopeAt = countAt = panelAt = scrollAt = CpfMotion.never;
    nopeRow = -1;
    countFrom = 0;
    panelUp = false;
    scrollFrom = scrollTo = 0;
  }

  void addFlight(int row, int from, int to, double at, int dir) {
    if (flightCount >= _flights) return;
    fRow[flightCount] = row;
    fFrom[flightCount] = from;
    fTo[flightCount] = to;
    fAt[flightCount] = at;
    fDir[flightCount] = dir;
    flightCount++;
  }
}

class CpfDriver {
  double t = 0,
      last = -10,
      amb = 0,
      scroll = 0,
      v = 0,
      sparkleAt = CpfMotion.never;
  int mode = 0, dragging = 0, homing = 0;
  List<CpfEvent> events = [];
  final scratch = CpfState();
}

class CpfFrame {
  double amb = 0, now = 0, scroll = 0, sparkle = -1;
  final state = CpfState();
}
