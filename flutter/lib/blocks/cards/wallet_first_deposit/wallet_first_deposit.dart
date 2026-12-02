import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import 'motion.dart';
import 'scene.dart';

/// A wallet moving from verification to its first deposit: a blue debit card lifts out of
/// the verification banner and docks in the header while balance, transactions, payees and
/// the spending chart reveal the funded state. A 10 s film (`WalletFirstDeposit.swift`);
/// tap the banner to fund and the docked card to return. Touch pauses the film, which
/// resumes 2 s after the last touch. Reduce Motion shows the funded state, and a tap swaps
/// states with a 200 ms fade. The content scrolls like Swift's `ScrollView`.
class WalletFirstDeposit extends StatefulWidget {
  const WalletFirstDeposit({super.key, this.autoPlay = true, this.previewTime});

  final bool autoPlay;

  /// Freezes the film at this loop time (seconds, taken `% 10`).
  final double? previewTime;

  @override
  State<WalletFirstDeposit> createState() => WalletFirstDepositState();
}

class WalletFirstDepositState extends State<WalletFirstDeposit>
    with SingleTickerProviderStateMixin, EngineClock {
  final playback = WfdPlayback();
  final look = WfdLook();
  final _frame = ValueNotifier<int>(0);
  final _scroll = ScrollController();
  final _bannerPress = WfdPress();
  final _cardPress = WfdPress();
  late final WfdPainter _painter = WfdPainter(look, repaint: _frame);

  bool _reducedFunded = true;
  double? _fadeStart;
  bool _fadeFunded = true;
  bool _voiceOver = false;
  int? _lastLanding;

  double _scale = 1;
  double _y0 = 0;
  int? _pointer;
  Offset _downAt = Offset.zero;
  WfdAction? _target;

  // Semantics state, rebuilt only when it changes.
  int _summary = 0;
  bool _bannerLive = true;
  bool _cardLive = false;

  @override
  void initState() {
    super.initState();
    playback.start(autoPlay: widget.autoPlay, at: 0);
    _sync();
  }

  @override
  void didChangeDependencies() {
    final voiceOver = MediaQuery.accessibleNavigationOf(context);
    if (voiceOver != _voiceOver) {
      _voiceOver = voiceOver;
      if (voiceOver) {
        // Do not strand assistive navigation in the untappable flight phase.
        playback.start(autoPlay: false, at: now, phase: WfdMotion.fundedPhase);
      } else {
        playback.setAutoPlay(widget.autoPlay && !reducedMotion, now);
      }
      _lastLanding = null;
      _sync();
    }
    super.didChangeDependencies();
  }

  @override
  void onReducedMotion(bool reduced) {
    _fadeStart = null;
    _lastLanding = null;
    _bannerPress.snap(0);
    _cardPress.snap(0);
    if (reduced) _reducedFunded = true;
    playback.start(
      autoPlay: widget.autoPlay && !reduced && !_voiceOver,
      at: now,
      phase: _reducedFunded ? WfdMotion.fundedPhase : 0,
    );
    _sync();
  }

  @override
  void didUpdateWidget(WalletFirstDeposit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.autoPlay != widget.autoPlay) {
      playback.setAutoPlay(
        widget.autoPlay && !reducedMotion && !_voiceOver,
        now,
      );
      wake();
    }
    if (oldWidget.previewTime != widget.previewTime) {
      _sync();
      wake();
    }
  }

  @override
  void dispose() {
    _frame.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The film's time now.
  double get phase {
    final preview = widget.previewTime;
    if (preview != null) return WfdMotion.normalized(preview);
    if (reducedMotion) return _reducedFunded ? WfdMotion.fundedPhase : 0;
    return playback.phase(now);
  }

  @override
  bool get moving =>
      widget.previewTime == null &&
      (playback.shouldTick(now) ||
          _bannerPress.moving(now) ||
          _cardPress.moving(now) ||
          _fadeStart != null);

  @override
  void onTick(double now, double dt) {
    final start = _fadeStart;
    if (start != null && now - start >= .1 && _reducedFunded != _fadeFunded) {
      _reducedFunded = _fadeFunded;
    }
    if (start != null && now - start >= .2) _fadeStart = null;
    final token = playback.landingToken(now);
    if (token != null && token != _lastLanding && !reducedMotion) {
      _lastLanding = token;
      HapticFeedback.lightImpact();
    }
    _sync(notify: true);
  }

  void _sync({bool notify = false}) {
    final p = phase;
    look.frame.at(p);
    look.bannerPress = _bannerPress.value(now);
    look.cardPress = _cardPress.value(now);
    final start = _fadeStart;
    if (start == null) {
      look.opacity = 1;
    } else {
      final t = now - start;
      look.opacity = t < .1
          ? 1 - _easeInOut(t / .1)
          : _easeInOut((t - .1) / .1);
    }
    final summary = p < 1.4 ? 0 : (p < 6.2 ? 1 : (p >= 8.4 ? 2 : 3));
    final bannerLive = p < 2.75 || p >= 9.7;
    final cardLive = p >= 3.3 && p < 9;
    if (summary != _summary ||
        bannerLive != _bannerLive ||
        cardLive != _cardLive) {
      _summary = summary;
      _bannerLive = bannerLive;
      _cardLive = cardLive;
      if (notify && mounted) setState(() {});
    }
    _frame.value++;
  }

  static double _easeInOut(double t) {
    final x = WfdMotion.clamp(t);
    return x < .5 ? 2 * x * x : 1 - math.pow(-2 * x + 2, 2) / 2;
  }

  // MARK: touch

  Rect get _bannerRect => Rect.fromCenter(
    center: Offset(601.875 * _scale, _y0 + 901.9 * _scale),
    width: 1159.25 * _scale,
    height: 313.8 * _scale,
  );

  Rect get _cardRect => Rect.fromCenter(
    center: Offset(595.5 * _scale, _y0 + 268.5 * _scale),
    width: 232 * .752 * _scale + 30,
    height: 147 * .752 * _scale + 30,
  );

  Offset _content(Offset local) =>
      local + Offset(0, _scroll.hasClients ? _scroll.offset : 0);

  void _down(PointerDownEvent event) {
    if (_pointer != null) return;
    _pointer = event.pointer;
    _downAt = event.localPosition;
    final p = _content(event.localPosition);
    if (!reducedMotion) playback.beginTouch(now);
    _target = null;
    if (_cardLive && _cardRect.contains(p)) {
      _target = WfdAction.empty;
    } else if (_bannerLive && _bannerRect.contains(p)) {
      _target = WfdAction.fund;
    }
    if (_target != null && !reducedMotion) {
      (_target == WfdAction.empty ? _cardPress : _bannerPress).to(1, now, .12);
    }
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || _target == null) return;
    if ((event.localPosition - _downAt).distance > 10) {
      // A scroll took the touch: the button lets go.
      _target = null;
      _bannerPress.to(0, now, .1);
      _cardPress.to(0, now, .1);
      wake();
    }
  }

  void _up(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    final target = _target;
    final inside =
        target != null &&
        (target == WfdAction.empty ? _cardRect : _bannerRect).contains(
          _content(event.localPosition),
        );
    if (target != null && inside) runAction(target);
    _release();
  }

  void _cancel(PointerCancelEvent event) {
    if (event.pointer == _pointer) _release();
  }

  void _release() {
    _pointer = null;
    _target = null;
    if (playback.isHeld) playback.endTouch(null, now);
    _bannerPress.to(0, now, .1);
    _cardPress.to(0, now, .1);
    wake();
  }

  /// Fund from the banner or return from the docked card, as the two Swift buttons do.
  void runAction(WfdAction action) {
    if (reducedMotion) {
      _fadeStart = now;
      _fadeFunded = action == WfdAction.fund;
    } else {
      playback.endTouch(action, now);
    }
    _sync(notify: true);
    wake();
  }

  static const _summaries = [
    'Wallet. Total balance zero dollars. Verification pending. No recent payments. Spent this week zero dollars.',
    'Wallet. Completing the first deposit preview.',
    'Wallet. Returning to the empty preview.',
    'Wallet. Total balance 6,790 dollars and 22 cents. Transactions: Hearth Coffee, purchase 4 dollars and 85 cents. Dieter E., received 109 dollars and 25 cents. Recent payees: Konstantin, Vasya, Aleksa, Joshua. Spent this week 983 dollars.',
  ];

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return ColoredBox(
      color: const Color(0xFFFFFFFF),
      child: Padding(
        padding: EdgeInsets.only(top: top),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            _scale = w / WfdMotion.referenceWidth;
            _y0 = -WfdMotion.referenceInset * _scale;
            final height = math.max(
              constraints.maxHeight,
              _y0 + WfdMotion.contentBottom * _scale,
            );
            final banner = _bannerRect, card = _cardRect;
            return ClipRect(
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _up,
                onPointerCancel: _cancel,
                child: SingleChildScrollView(
                  controller: _scroll,
                  physics: const BouncingScrollPhysics(),
                  child: SizedBox(
                    width: w,
                    height: height,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: CustomPaint(painter: _painter),
                          ),
                        ),
                        Positioned.fromRect(
                          rect: Rect.fromCenter(
                            center: Offset(445 * _scale, _y0 + 535 * _scale),
                            width: 800 * _scale,
                            height: 220 * _scale,
                          ),
                          child: Semantics(
                            container: true,
                            label: _summaries[_summary],
                            child: const SizedBox.expand(),
                          ),
                        ),
                        if (_bannerLive)
                          Positioned.fromRect(
                            rect: banner,
                            child: Semantics(
                              container: true,
                              button: true,
                              label:
                                  'Complete verification and preview your first deposit',
                              hint: 'This is a local demonstration',
                              onTap: () => runAction(WfdAction.fund),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        if (_cardLive)
                          Positioned.fromRect(
                            rect: card,
                            child: Semantics(
                              container: true,
                              button: true,
                              label: 'Debit card. Return to empty wallet',
                              onTap: () => runAction(WfdAction.empty),
                              child: const SizedBox.expand(),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
