import 'dart:math' as math;

/// Numbers and pure functions of time for Wallet First Deposit, ported from
/// `WalletFirstDepositMotion.swift`, `WalletFirstDepositFrame.swift` and
/// `WalletFirstDepositPlayback.swift`. Everything is in seconds; the art is drawn
/// on Swift's 1206 px reference sheet.
abstract final class WfdMotion {
  static const loop = 10.0;
  static const referenceWidth = 1206.0;
  static const referenceInset = 186.0;
  static const contentBottom = 2780.0;

  /// The funded frame Reduce Motion (and VoiceOver) rests on.
  static const fundedPhase = 6.2;

  static double clamp(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double raw(double v, double from, double to) =>
      clamp((v - from) / (to - from));
  static double out(double p) => cubic(p, .23, 1, .32, 1);
  static double inOut(double p) => cubic(p, .77, 0, .175, 1);

  /// Swift's 18-step bisection of a cubic bezier ease (kept as is, not `Cubic`).
  static double cubic(double p, double x1, double y1, double x2, double y2) {
    final x = clamp(p);
    if (x == 0 || x == 1) return x;
    var lo = 0.0;
    var hi = 1.0;
    for (var i = 0; i < 18; i++) {
      final t = (lo + hi) / 2;
      final u = 1 - t;
      final at = 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t;
      if (at < x) {
        lo = t;
      } else {
        hi = t;
      }
    }
    final t = (lo + hi) / 2;
    final u = 1 - t;
    return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t;
  }

  // Springs: (omega, zeta).
  static const flight = (11.4, .72);
  static const ui = (15.7, .8);
  static const pop = (12.6, .55);

  static double spring(double seconds, (double, double) kind) {
    if (seconds <= 0) return 0;
    final (omega, zeta) = kind;
    final damped = omega * math.sqrt(1 - zeta * zeta);
    final envelope = math.exp(-zeta * omega * seconds);
    if (envelope < .0001) return 1;
    return 1 -
        envelope *
            (math.cos(damped * seconds) +
                zeta * omega / damped * math.sin(damped * seconds));
  }

  static double normalized(double time) => ((time % loop) + loop) % loop;

  static double lerp(double a, double b, double p) => a + (b - a) * p;
}

/// The scalar choreography at one loop time (`WalletFirstDepositFrame`). Mutable so the
/// painter reuses one instance per frame.
class WfdFrame {
  double t = 0;
  double fill = 0, copy = 0, cardSqueeze = 0, flight = 0, lift = 0, tilt = 0;
  double sheen = 0, banner = 0, dot = 0, balance = 0, reflow = 0, reflow2 = 0;
  double pill0 = 0, pill1 = 0, txHead = 0, txCard = 0, txRow0 = 0, txRow1 = 0;
  double green = 0, actionsOut = 0;
  double card0 = 0, card1 = 0, card2 = 0, card3 = 0;
  double orb0 = 0, orb1 = 0, orb2 = 0, orb3 = 0;
  double names = 0, plot = 0, plotA = 0, line = 0, forecast = 0;
  double spentValue = 0, label = 0;

  void at(double seconds) {
    final t = WfdMotion.normalized(seconds);
    this.t = t;
    double seg(double a, double b) => WfdMotion.raw(t, a, b);
    const out = WfdMotion.out;
    const inOut = WfdMotion.inOut;
    const spring = WfdMotion.spring;
    if (t < 8.4) {
      final flightLinear = seg(2.75, 3.3);
      double pills(double k) => spring(t - 3.6 - k * .06, WfdMotion.ui);
      double tx(double k) => out(seg(3.9 + k * .05, 4.35 + k * .05));
      double card(double k) => inOut(seg(3.35 + k * .04, 4.3 + k * .04));
      double orb(double k) => spring(t - 4.2 - k * .06, WfdMotion.pop);
      fill = inOut(seg(1.4, 2.6));
      copy = inOut(seg(2.4, 2.7));
      cardSqueeze = .04 * out(seg(2.6, 2.75)) * (1 - out(seg(2.75, 2.95)));
      flight = spring(t - 2.75, WfdMotion.flight);
      lift = math.sin(math.pi * flightLinear);
      tilt = -8 * math.sin(math.pi * math.pow(flightLinear, .75).toDouble());
      sheen = seg(3.45, 3.95);
      banner = out(seg(2.9, 3.4));
      dot = out(seg(3.3, 3.55));
      balance = seg(3.3, 4.3);
      reflow = inOut(seg(3.25, 4.0));
      reflow2 = inOut(seg(3.35, 4.1));
      pill0 = pills(0);
      pill1 = pills(1);
      txHead = tx(0);
      txCard = tx(1);
      txRow0 = tx(2);
      txRow1 = tx(3);
      green = inOut(seg(4.5, 4.9));
      actionsOut = out(seg(3.2, 3.45));
      card0 = card(0);
      card1 = card(1);
      card2 = card(2);
      card3 = out(seg(4.1, 4.6));
      orb0 = orb(0);
      orb1 = orb(1);
      orb2 = orb(2);
      orb3 = orb(3);
      names = out(seg(4.35, 4.85));
      plot = inOut(seg(4.6, 5.4));
      plotA = out(seg(4.6, 5.0));
      line = inOut(seg(4.85, 6.0));
      forecast = out(seg(5.3, 6.0));
      spentValue = seg(4.8, 5.6);
      label = inOut(seg(5.3, 5.7));
    } else {
      double o(double a, double b) => 1 - out(seg(a, b));
      final glide = 1 - inOut(seg(9, 9.6));
      final bannerIn = out(seg(9.25, 9.7));
      double card(double k) => 1 - inOut(seg(8.7 + k * .03, 9.35 + k * .03));
      fill = t < 9.1 ? 1 : 0;
      copy = t < 9.1 ? 1 : 0;
      cardSqueeze = 0;
      flight = glide;
      lift = .45 * math.sin(math.pi * seg(9.0, 9.6));
      tilt = 4 * math.sin(math.pi * seg(9.0, 9.6));
      sheen = 0;
      banner = 1 - bannerIn;
      dot = o(9.6, 9.9);
      balance = 1 - inOut(seg(8.5, 9.1));
      reflow = 1 - inOut(seg(8.75, 9.35));
      reflow2 = 1 - inOut(seg(8.8, 9.4));
      pill0 = o(8.5, 8.75);
      pill1 = o(8.46, 8.71);
      txHead = o(8.55, 8.8);
      txCard = o(8.5, 8.75);
      txRow0 = o(8.4, 8.62);
      txRow1 = o(8.43, 8.65);
      green = o(8.4, 8.6);
      actionsOut = 1 - out(seg(9.4, 9.85));
      card0 = card(0);
      card1 = card(1);
      card2 = card(2);
      card3 = o(8.45, 8.75);
      orb0 = o(8.4, 8.65);
      orb1 = o(8.43, 8.68);
      orb2 = o(8.46, 8.71);
      orb3 = o(8.4, 8.6);
      names = o(8.4, 8.6);
      plot = 1 - inOut(seg(8.6, 9.2));
      plotA = 1 - out(seg(9.0, 9.5));
      line = 1 - inOut(seg(8.4, 8.8));
      forecast = o(8.4, 8.7);
      spentValue = 1 - seg(8.5, 9.0);
      label = 1 - inOut(seg(8.6, 8.9));
    }
  }
}

enum WfdAction { fund, empty }

enum _Mode { automatic, stationary, funding, returning }

/// Event-owned clock (`WalletFirstDepositPlayback`): drawing samples it without
/// writing state every frame. The scene-phase pause of Swift is left out (Flutter
/// mutes the ticker in the background).
class WfdPlayback {
  _Mode _mode = _Mode.stationary;
  double _from = 0;
  double _started = 0;
  double _resume = double.infinity;
  double? _heldAt;
  int _sequence = 0;
  bool autoPlay = false;

  bool get isHeld => _heldAt != null;

  void start({required bool autoPlay, required double at, double phase = 0}) {
    _resume = double.infinity;
    _heldAt = null;
    _sequence = 0;
    this.autoPlay = autoPlay;
    _started = at;
    _from = WfdMotion.normalized(phase);
    _mode = autoPlay ? _Mode.automatic : _Mode.stationary;
  }

  void setAutoPlay(bool enabled, double now) {
    final current = phase(now);
    final time = _effective(now);
    autoPlay = enabled;
    if (_mode == _Mode.automatic || _mode == _Mode.stationary) {
      _from = current;
      _started = time;
      _resume = time + 2;
      _mode = _Mode.stationary;
    }
  }

  void beginTouch(double now) {
    _heldAt ??= now;
  }

  void endTouch(WfdAction? action, double now) {
    final current = phase(now);
    final time = now;
    if (action == null &&
        (_mode == _Mode.funding || _mode == _Mode.returning)) {
      // Cancellation releases the finger, not the in-flight state transition.
      final held = _heldAt;
      if (held != null) _started += math.max(0, time - held);
      _heldAt = null;
      _resume = time + 2;
      return;
    }
    _heldAt = null;
    _from = current;
    _started = time;
    _resume = time + 2;
    _mode = _Mode.stationary;
    _sequence += 1;
    if (action == WfdAction.fund && (current < 2.75 || current >= 9.7)) {
      _from = current >= 9.7 ? 1.4 : math.max(1.4, current);
      _mode = _Mode.funding;
    } else if (action == WfdAction.empty && current >= 3.3 && current < 9) {
      _from = current >= 6.2 ? math.max(8.4, current) : current;
      _mode = _Mode.returning;
    }
  }

  bool shouldTick(double now) {
    if (autoPlay) return true;
    final elapsed = math.max(0.0, _effective(now) - _started);
    switch (_mode) {
      case _Mode.automatic:
      case _Mode.stationary:
        return false;
      case _Mode.funding:
        return elapsed < math.max(0.0, 6.2 - _from);
      case _Mode.returning:
        return elapsed <
            math.max(0.0, 6.2 - _from) / 2.5 + 10 - math.max(8.4, _from);
    }
  }

  double phase(double now) {
    final time = _effective(now);
    final elapsed = math.max(0.0, time - _started);
    switch (_mode) {
      case _Mode.automatic:
        return WfdMotion.normalized(_from + elapsed);
      case _Mode.stationary:
        return autoPlay && time >= _resume
            ? WfdMotion.normalized(_from + time - _resume)
            : _from;
      case _Mode.funding:
        final duration = math.max(0.0, 6.2 - _from);
        if (elapsed < duration) return _from + elapsed;
        return _afterTransition(6.2, duration, time);
      case _Mode.returning:
        final finish = math.max(0.0, 6.2 - _from) / 2.5;
        if (elapsed < finish) return _from + elapsed * 2.5;
        final returnStart = math.max(8.4, _from);
        final duration = finish + 10 - returnStart;
        if (elapsed < duration) return returnStart + elapsed - finish;
        return _afterTransition(0, duration, time);
    }
  }

  /// A stable token at the manually requested landing, never during automatic cycles.
  int? landingToken(double now) {
    if (_mode != _Mode.funding || _from >= 3.22) return null;
    final elapsed = _effective(now) - _started;
    return elapsed >= 3.22 - _from && elapsed < 6.2 - _from ? _sequence : null;
  }

  double _afterTransition(double endpoint, double duration, double time) {
    final nextStart = math.max(_resume, _started + duration);
    return autoPlay && time >= nextStart
        ? WfdMotion.normalized(endpoint + time - nextStart)
        : endpoint;
  }

  double _effective(double now) => math.min(now, _heldAt ?? now);
}

/// A closed-form press value (`withAnimation(.timingCurve(.23, 1, .32, 1))`).
class WfdPress {
  double _from = 0, _to = 0, _start = 0, _duration = 1;

  double value(double now) => _duration <= 0
      ? _to
      : WfdMotion.lerp(_from, _to, WfdMotion.out((now - _start) / _duration));

  bool moving(double now) => now - _start < _duration && _from != _to;

  void to(double target, double now, double duration) {
    final current = value(now);
    if (current == target && _to == target) return;
    _from = current;
    _to = target;
    _start = now;
    _duration = duration;
  }

  void snap(double v) {
    _from = _to = v;
    _duration = 0;
  }
}
