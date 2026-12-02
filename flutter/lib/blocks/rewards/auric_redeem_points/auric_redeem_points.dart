import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../../../shared/engine_clock.dart';
import '../../../shared/paint_kit.dart';
import 'artwork.dart';
import 'motion.dart';

typedef _M = AuricRedeemPointsMotion;

/// A violet-and-gold rewards screen: a minted coin over 120 points, a tier rail, an active and
/// an expired reward and two pill actions. Press and drag the coin to tilt its gold; letting go
/// sweeps a light across it, morphs its glint from a star to a lens and springs it back. Redeem
/// grows the headphones card into its details. With [autoPlay] the coin plays its press,
/// release and slow turn on an 8-second loop.
class AuricRedeemPoints extends StatefulWidget {
  const AuricRedeemPoints({super.key, this.autoPlay = true, this.previewTime});

  static const loop = AuricRedeemPointsMotion.loop;

  final bool autoPlay;

  /// Freezes the loop at one moment (seconds, taken `% loop`); touch is off.
  final double? previewTime;

  @override
  State<AuricRedeemPoints> createState() => AuricRedeemPointsState();
}

class _Contact {
  _Contact(this.origin, this.start);
  final AuricMintPose origin;
  final double start;
  double dx = 0, dy = 0;
}

class _Release {
  const _Release(this.origin, this.start, this.velocity, this.celebrate);
  final AuricMintPose origin;
  final double start;
  final AuricMintVelocity velocity;
  final bool celebrate;
}

/// Button ids for the press look.
const _redeem = 1, _claim = 2, _later = 3, _ok = 10, _close = 11, _action = 12;

class AuricRedeemPointsState extends State<AuricRedeemPoints>
    with SingleTickerProviderStateMixin, EngineClock {
  final _coinFrame = ValueNotifier(0);
  final _contentFrame = ValueNotifier(0);
  final _overlayFrame = ValueNotifier(0);

  AuricMintPose pose = AuricMintPose();
  double _epoch = 0;
  _Contact? _contact;
  _Release? _release;
  double? _resumeAt;
  AuricMintPose? _paused;
  double? _dimDown, _dimUp;

  // Details.
  bool detailsVisible = false, detailsReady = false, _opening = false;
  double _detailFrom = 0, _detailStart = 0, detailProgress = 0;

  // The alert.
  String? message;
  double _alertAt = 0, _alertGoneAt = -1;
  String _alertText = '';

  // Pressed pills.
  int _pressId = 0;
  double _pressDown = 0, _pressFrom = 0;
  double? _pressUp;

  // Pointer routing.
  int? _pointer;
  int _target = 0;
  bool _outside = false;
  VelocityTracker? _velocity;
  Offset _start = Offset.zero;
  double _scale = 1;
  Offset _origin = Offset.zero;
  Size? _size;
  AuricBackground? _background;

  bool get _previewing => widget.previewTime != null;
  bool get obscured => detailsVisible || message != null;

  @override
  void initState() {
    super.initState();
    _pose();
    if (!AuricRedeemPointsResources.ready) {
      AuricRedeemPointsResources.load().then((_) {
        if (!mounted) return;
        _background = null;
        setState(() {});
        _bump();
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => wake());
  }

  AuricMintPose _poseAt(double t) {
    if (reducedMotion) return AuricMintPose();
    final preview = widget.previewTime;
    if (preview != null) return _M.preview(preview);
    final paused = _paused;
    if (paused != null) return paused;
    final contact = _contact;
    if (contact != null) {
      return _M.pressed(
        contact.origin,
        t - contact.start,
        contact.dx,
        contact.dy,
      );
    }
    final release = _release;
    if (release != null) {
      return _M.release(
        t - release.start,
        release.origin,
        release.velocity,
        release.celebrate,
      );
    }
    return widget.autoPlay && _resumeAt == null && !obscured
        ? _M.preview(t - _epoch)
        : AuricMintPose();
  }

  void _pose() => pose = _poseAt(now);

  double get _dim {
    final down = _dimDown;
    if (down == null) return 0;
    final up = _dimUp;
    final into = clamp01((now - down) / .12);
    if (up == null) return into;
    return clamp01((up - down) / .12) * (1 - clamp01((now - up - .15) / .15));
  }

  double _pressAmount(int id) {
    if (id != _pressId) return 0;
    final up = _pressUp;
    if (up == null) {
      final t = clamp01((now - _pressDown) / .12);
      return 1 - (1 - t) * (1 - t);
    }
    final t = clamp01((now - up) / .1);
    return _pressFrom * (1 - t) * (1 - t);
  }

  AuricPress _press(int id) => AuricPress(_pressAmount(id), reducedMotion);

  bool get _coinMoving =>
      !reducedMotion &&
      (_contact != null ||
          _release != null ||
          _resumeAt != null ||
          (widget.autoPlay && !obscured));

  bool get _detailMoving => detailsVisible && (_opening ? !detailsReady : true);

  bool get _alertMoving =>
      (message != null && now - _alertAt < .2) ||
      (_alertGoneAt >= 0 && now - _alertGoneAt < .15);

  bool get _pressMoving =>
      _pressId != 0 && (_pressUp == null ? true : now - _pressUp! < .1);

  bool get _dimMoving =>
      _dimDown != null && (_dimUp == null || now - _dimUp! < .3);

  @override
  bool get moving =>
      !_previewing &&
      (_coinMoving ||
          _detailMoving ||
          _alertMoving ||
          _pressMoving ||
          _dimMoving);

  @override
  void onTick(double now, double dt) {
    final resume = _resumeAt;
    if (resume != null && now >= resume && _contact == null && !obscured) {
      _release = null;
      _resumeAt = null;
      _epoch = now;
    }
    if (detailsVisible) _stepDetails();
    if (_alertGoneAt >= 0 && now - _alertGoneAt >= .15) _alertGoneAt = -1;
    if (_pressUp != null && now - _pressUp! >= .1) {
      _pressId = 0;
      _pressUp = null;
    }
    if (_dimUp != null && now - _dimUp! >= .3) {
      _dimDown = null;
      _dimUp = null;
    }
    _pose();
    _coinFrame.value++;
    if (detailsVisible ||
        message != null ||
        _alertGoneAt >= 0 ||
        _pressId >= _ok) {
      _overlayFrame.value++;
    }
    if (_pressId != 0 && _pressId < _ok) _contentFrame.value++;
  }

  void _stepDetails() {
    final t = now - _detailStart;
    if (_opening) {
      if (reducedMotion) {
        detailProgress =
            _detailFrom + (1 - _detailFrom) * ease(Curves.easeOut, t / .15);
        if (t >= .15) _opened();
      } else {
        detailProgress = spring(
          _detailFrom,
          1,
          t,
          stiffness: springStiffness(.3),
          damping: .85,
        );
        if (t >= .35) _opened();
      }
    } else {
      final duration = reducedMotion ? .12 : .2;
      final curve = reducedMotion ? Curves.easeOut : easeOutStrong;
      detailProgress = _detailFrom * (1 - ease(curve, t / duration));
      if (t >= duration) {
        detailProgress = 0;
        _setObscured(() => detailsVisible = false);
      }
    }
  }

  void _opened() {
    if (detailsReady) return;
    detailProgress = 1;
    detailsReady = true;
    setState(() {});
  }

  /// Changes what covers the coin, pausing it under a cover and releasing it after.
  void _setObscured(void Function() change) {
    final was = obscured;
    final current = _poseAt(now);
    setState(change);
    if (!was && obscured) {
      _paused = current;
      _contact = null;
      _release = null;
      _resumeAt = null;
      _dimDown = _dimUp = null;
    } else if (was && !obscured) {
      final origin = _paused ?? AuricMintPose();
      _paused = null;
      _release = _Release(origin, now, const AuricMintVelocity(), false);
      _resumeAt = now + _M.resume;
    }
    _pose();
    _bump();
    wake();
  }

  void openDetails() {
    if (detailsVisible || _previewing) return;
    _setObscured(() {
      detailsVisible = true;
      detailsReady = false;
      _opening = true;
      _detailFrom = 0;
      detailProgress = 0;
      _detailStart = now;
    });
  }

  void closeDetails() {
    if (!detailsVisible || !_opening) return;
    setState(() {
      _opening = false;
      detailsReady = false;
      _detailFrom = detailProgress;
      _detailStart = now;
    });
    _bump();
    wake();
  }

  void showMessage(String text) {
    if (_previewing) return;
    _setObscured(() {
      message = text;
      _alertText = text;
      _alertAt = now;
    });
  }

  void dismissMessage() {
    if (message == null) return;
    _setObscured(() => message = null);
    _alertGoneAt = now;
  }

  double get _alertShown {
    if (message != null) return ease(Curves.easeOut, (now - _alertAt) / .2);
    if (_alertGoneAt >= 0)
      return 1 - ease(Curves.easeOut, (now - _alertGoneAt) / .15);
    return 0;
  }

  /// The accessibility action of the coin: a celebrated release from a pressed pose.
  void previewFinish() {
    if (_previewing || obscured) return;
    if (reducedMotion) {
      _dimDown = now;
      _dimUp = now;
    } else {
      _release = _Release(
        AuricMintPose(scaleX: 1.045, scaleY: .9, morph: .7),
        now,
        const AuricMintVelocity(),
        true,
      );
    }
    _resumeAt = now + _M.resume;
    _pose();
    _bump();
    wake();
  }

  void _bump() {
    _coinFrame.value++;
    _contentFrame.value++;
    _overlayFrame.value++;
  }

  @override
  void onReducedMotion(bool reduced) {
    _contact = null;
    _release = null;
    _resumeAt = null;
    _paused = obscured ? AuricMintPose() : null;
    _dimDown = _dimUp = null;
    _epoch = now;
    if (reduced && detailsVisible) {
      if (_opening) {
        detailProgress = 1;
        detailsReady = true;
      } else {
        detailsVisible = false;
      }
    }
    _pose();
    _bump();
  }

  @override
  void didUpdateWidget(AuricRedeemPoints oldWidget) {
    super.didUpdateWidget(oldWidget);
    _pose();
    _bump();
    wake();
  }

  // MARK: pointers

  Offset _design(Offset p) => (p - _origin) / _scale;

  void _pressStart(int id) {
    _pressId = id;
    _pressDown = now;
    _pressUp = null;
  }

  void _pressEnd() {
    if (_pressId == 0) return;
    _pressFrom = _pressAmount(_pressId);
    _pressUp = now;
  }

  Rect _actionHitbox() {
    final c = AuricDetailPainter.buttonCenter(detailProgress);
    return Rect.fromCenter(
      center: c,
      width: AuricDetailPainter.buttonWidth(detailProgress),
      height: 48,
    );
  }

  void _down(PointerDownEvent event) {
    if (_previewing || _pointer != null) return;
    final p = _design(event.localPosition);
    _pointer = event.pointer;
    _target = 0;
    _outside = false;
    _start = p;
    if (message != null) {
      if (AuricLayout.alertOk.contains(p)) _target = _ok;
    } else if (detailsVisible) {
      final g = reducedMotion ? 1.0 : clamp01(detailProgress);
      if (detailsReady && AuricLayout.close.contains(p)) {
        _target = _close;
      } else if (detailsReady && _actionHitbox().contains(p)) {
        _target = _action;
      } else if (!AuricDetailPainter.surface(g).contains(p)) {
        _outside = true;
      }
    } else if (AuricLayout.coinFrame.contains(p)) {
      _velocity = VelocityTracker.withKind(event.kind)
        ..addPosition(event.timeStamp, event.localPosition);
      _contact = _Contact(_poseAt(now), now);
      _release = null;
      _resumeAt = null;
      if (reducedMotion) {
        _dimDown = now;
        _dimUp = null;
      }
    } else if (AuricLayout.redeem.contains(p)) {
      _target = _redeem;
    } else if (AuricLayout.claim.contains(p)) {
      _target = _claim;
    } else if (AuricLayout.notNow.contains(p)) {
      _target = _later;
    }
    if (_target != 0) _pressStart(_target);
    _pose();
    _bump();
    wake();
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final contact = _contact;
    if (contact == null) return;
    _velocity?.addPosition(event.timeStamp, event.localPosition);
    final p = _design(event.localPosition);
    contact
      ..dx = p.dx - _start.dx
      ..dy = p.dy - _start.dy;
    _pose();
    _coinFrame.value++;
  }

  void _up(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointer = null;
    final p = _design(event.localPosition);
    final cancelled = event is PointerCancelEvent;
    final contact = _contact;
    if (contact != null) {
      final v = cancelled
          ? Offset.zero
          : (_velocity?.getVelocity().pixelsPerSecond ?? Offset.zero) / _scale;
      _velocity = null;
      final held = now - contact.start;
      final origin = _M.pressed(contact.origin, held, contact.dx, contact.dy);
      final velocity = _M.pressedVelocity(
        contact.origin,
        held,
        contact.dx,
        contact.dy,
        v.dx,
        v.dy,
      );
      final celebrate = !cancelled;
      _release = _Release(origin, now, velocity, celebrate);
      _contact = null;
      _resumeAt = now + _M.resume;
      if (_dimDown != null) _dimUp = now;
      if (celebrate && !reducedMotion) HapticFeedback.lightImpact();
    } else if (_target != 0) {
      final target = _target;
      _pressEnd();
      final inside = switch (target) {
        _ok => AuricLayout.alertOk,
        _close => AuricLayout.close,
        _action => _actionHitbox(),
        _redeem => AuricLayout.redeem,
        _claim => AuricLayout.claim,
        _ => AuricLayout.notNow,
      }.inflate(20).contains(p);
      if (inside && !cancelled) _activate(target);
    } else if (_outside && !cancelled) {
      closeDetails();
    }
    _target = 0;
    _pose();
    _bump();
    wake();
  }

  void _activate(int target) {
    switch (target) {
      case _ok:
        dismissMessage();
      case _close || _action:
        closeDetails();
      case _redeem:
        openDetails();
      case _claim:
        showMessage('Keep earning points to unlock your next offer.');
      case _later:
        showMessage('Your offers will be here when you return.');
    }
  }

  // MARK: build

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        _scale = math.min(size.width / 393, size.height / 852);
        _origin = Offset(
          (size.width - 393 * _scale) / 2,
          (size.height - 852 * _scale) / 2,
        );
        if (_size != size || _background == null) {
          _size = size;
          _background = AuricBackground(size);
        }
        final background = _background!;
        Widget control(
          Rect r,
          String label, {
          String? hint,
          VoidCallback? onTap,
          bool enabled = true,
        }) => Positioned(
          left: _origin.dx + r.left * _scale,
          top: _origin.dy + r.top * _scale,
          width: r.width * _scale,
          height: r.height * _scale,
          child: Semantics(
            container: true,
            button: onTap != null || !enabled,
            enabled: enabled,
            label: label,
            hint: hint,
            onTap: onTap,
            child: const SizedBox.expand(),
          ),
        );
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerUp: _up,
          onPointerCancel: _up,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(painter: _BackgroundPainter(background)),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _CoinPainter(this, _origin, _scale),
                ),
              ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _ContentPainter(this, _origin, _scale),
                  ),
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _OverlayPainter(this, _origin, _scale, background),
                ),
              ),
              if (!obscured) ...[
                control(
                  AuricLayout.coinFrame,
                  'Gold rewards coin',
                  hint:
                      'Activate to preview the gold finish. Your points do not change.',
                  onTap: previewFinish,
                ),
                control(
                  Rect.fromCenter(
                    center: const Offset(196.5, 267),
                    width: 160,
                    height: 64,
                  ),
                  '120 points, available to redeem',
                ),
                control(
                  AuricLayout.redeem,
                  'Redeem headphones for 600 points',
                  onTap: openDetails,
                ),
                control(
                  Rect.fromCenter(
                    center: const Offset(289, 611),
                    width: 132,
                    height: 44,
                  ),
                  'Sneaker reward expired',
                  enabled: false,
                ),
                control(
                  AuricLayout.claim,
                  'Claim Offer',
                  onTap: () => showMessage(
                    'Keep earning points to unlock your next offer.',
                  ),
                ),
                control(
                  AuricLayout.notNow,
                  'Not Now',
                  onTap: () =>
                      showMessage('Your offers will be here when you return.'),
                ),
              ],
              if (detailsVisible && message == null) ...[
                control(
                  AuricDetailPainter.surface(1),
                  'Headphones reward details. 600 points required. You need 480 more points.',
                ),
                if (detailsReady) ...[
                  control(
                    AuricLayout.close,
                    'Close reward details',
                    onTap: closeDetails,
                  ),
                  control(
                    _actionHitbox(),
                    'Keep earning points',
                    hint:
                        'Close reward details and return to your available rewards.',
                    onTap: closeDetails,
                  ),
                ],
              ],
              if (message != null) ...[
                control(AuricLayout.alert, 'Rewards. $message'),
                control(AuricLayout.alertOk, 'OK', onTap: dismissMessage),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _coinFrame.dispose();
    _contentFrame.dispose();
    _overlayFrame.dispose();
    super.dispose();
  }
}

class _BackgroundPainter extends CustomPainter {
  _BackgroundPainter(this.background);
  final AuricBackground background;
  final bool grain = AuricRedeemPointsResources.grain != null;

  @override
  void paint(Canvas canvas, Size size) => background.paint(canvas);

  @override
  bool shouldRepaint(_BackgroundPainter old) =>
      old.background != background || old.grain != grain;
}

abstract class _DesignPainter extends CustomPainter {
  _DesignPainter(this.state, this.origin, this.scale, Listenable repaint)
    : super(repaint: repaint);
  final AuricRedeemPointsState state;
  final Offset origin;
  final double scale;

  void paintDesign(Canvas canvas);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(origin.dx, origin.dy)
      ..scale(scale);
    paintDesign(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DesignPainter old) =>
      old.origin != origin || old.scale != scale;
}

class _CoinPainter extends _DesignPainter {
  _CoinPainter(AuricRedeemPointsState state, Offset origin, double scale)
    : super(state, origin, scale, state._coinFrame);

  @override
  void paintDesign(Canvas canvas) => AuricMintPainter.paint(
    canvas,
    state.pose,
    coinOpacity: 1 - .16 * state._dim,
  );
}

class _ContentPainter extends _DesignPainter {
  _ContentPainter(AuricRedeemPointsState state, Offset origin, double scale)
    : super(state, origin, scale, state._contentFrame);

  @override
  void paintDesign(Canvas canvas) {
    final pressed = state._pressId; // 1 Redeem, 2 Claim Offer, 3 Not Now
    paintAuricContent(
      canvas,
      hideLeftCard: state.detailsVisible && !state.reducedMotion,
      pressed: pressed < _ok ? pressed : 0,
      press: state._press(pressed),
    );
  }
}

class _OverlayPainter extends _DesignPainter {
  _OverlayPainter(
    AuricRedeemPointsState state,
    Offset origin,
    double scale,
    this.background,
  ) : super(state, origin, scale, state._overlayFrame);
  final AuricBackground background;
  final _toDesign = Matrix4.identity();

  @override
  void paintDesign(Canvas canvas) {
    if (state.detailsVisible) {
      _toDesign
        ..setIdentity()
        ..scaleByDouble(1 / scale, 1 / scale, 1, 1)
        ..translateByDouble(-origin.dx, -origin.dy, 0, 1);
      AuricDetailPainter.paint(
        canvas,
        progress: state.detailProgress,
        reduced: state.reducedMotion,
        toDesign: _toDesign,
        backdrop: background.paint,
        actionPress: state._press(_action),
        closePress: state._press(_close),
      );
    }
    paintAuricAlert(
      canvas,
      state._alertText,
      state._alertShown,
      state._press(_ok),
    );
  }
}
