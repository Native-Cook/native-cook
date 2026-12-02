import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:flutter/physics.dart';

enum BallDragAxis { undecided, turn, look }

/// Gesture and camera motion based on ChooseYourBallCarousel, Geometry, Tilt and Gestures in Swift
/// and their Compose equivalents. The renderer supplies its own catalogue, mesh and artwork.
class ChooseYourBallMotion {
  ChooseYourBallMotion({required this.slotCount, int initialSlot = 0})
    : assert(slotCount > 0),
      _offset = (initialSlot % slotCount).toDouble();

  static const _stride = 128.0;
  static const _projectionSeconds = .18;
  static const _snapSpring = SpringDescription(
    mass: 1,
    stiffness: 130,
    damping: 18,
  );
  static const _tiltSpring = SpringDescription(
    mass: .9,
    stiffness: 150,
    damping: 17,
  );

  static const cameraDistance = 5.9;
  static const cameraFieldOfViewDegrees = 26.0;
  static const cameraNear = .1;
  static const cameraFar = 100.0;
  static const centerHeightFraction = .47;

  final int slotCount;
  double _offset;
  double _tilt = 0;
  double _panStart = 0;
  double _panHome = 0;
  Offset? _down;
  Offset _origin = Offset.zero;
  bool _panFailed = false;
  bool _lookFailed = false;
  BallDragAxis _axis = BallDragAxis.undecided;
  _Landing? _turnLanding;
  _Landing? _tiltLanding;
  bool _reduceMotion = false;

  double get offset => _offset;
  double get tilt => _tilt;
  int get selectedSlot => _nearestSlot(_offset) % slotCount;
  double get yaw => -(_offset - _offset.floorToDouble()) * 2 * math.pi;
  BallDragAxis get axis => _axis;
  bool get moving => _turnLanding != null || _tiltLanding != null;

  ({double x, double y, double z}) get cameraPosition {
    final angle = _tilt.clamp(-1, 1) * 25 * math.pi / 180;
    return (
      x: 0,
      y: math.sin(angle) * cameraDistance,
      z: math.cos(angle) * cameraDistance,
    );
  }

  static double stageSize(double width, double height) =>
      math.min(460.0, width * 1.06) * (height < 740 ? .86 : 1);

  static int _nearestSlot(double offset) => (offset + .5).floor();

  static double _resist(double distance, double coefficient) {
    final excess = distance.abs() - 1;
    return excess <= 0
        ? distance
        : distance.sign * (1 + excess / (1 + excess * coefficient));
  }

  set reduceMotion(bool value) {
    if (_reduceMotion == value) return;
    _reduceMotion = value;
    if (value) {
      _offset = _turnLanding?.target ?? _offset;
      _turnLanding = null;
      _tiltLanding = null;
      _tilt = 0;
      _lookFailed = true;
    }
  }

  void begin(Offset position) {
    _down = position;
    _turnLanding = null;
    _panStart = _offset;
    _panHome = _nearestSlot(_offset).toDouble();
    _axis = BallDragAxis.undecided;
    _panFailed = false;
    _lookFailed = _reduceMotion;
  }

  /// A drag starts counting travel at the sample that claims the axis.
  void move(Offset position) {
    final down = _down;
    if (down == null) return;
    if (_axis == BallDragAxis.undecided) {
      final travel = position - down;
      _panFailed = _panFailed || travel.dy.abs() > 28;
      _lookFailed = _lookFailed || travel.dx.abs() > 28;
      if (!_panFailed && travel.dx.abs() > 10) {
        _axis = BallDragAxis.turn;
      } else if (!_lookFailed && travel.dy.abs() > 10) {
        _axis = BallDragAxis.look;
      } else {
        return;
      }
      _origin = position;
    }
    final travel = position - _origin;
    if (_axis == BallDragAxis.turn) {
      _offset =
          _panHome + _resist(_panStart - travel.dx / _stride - _panHome, 6);
    } else if (!_reduceMotion) {
      _tiltLanding = null;
      _tilt = _resist(travel.dy / 190, 2.6);
    }
  }

  /// Returns true if the gesture never acquired a drag axis and can be handled as a tap.
  bool release({double velocityX = 0, bool cancelled = false}) {
    if (_down == null) return false;
    final tapped = !cancelled && _axis == BallDragAxis.undecided;
    if (_axis == BallDragAxis.turn) {
      final projected = _offset - velocityX / _stride * _projectionSeconds;
      final destination = cancelled
          ? _offset
          : projected.clamp(_panHome - 1, _panHome + 1);
      _settle(_nearestSlot(destination.toDouble()).toDouble());
    }
    if (_tilt != 0 && _tiltLanding == null) {
      _tiltLanding = _Landing(_tiltSpring, _tilt, 0);
    }
    _down = null;
    _axis = BallDragAxis.undecided;
    return tapped;
  }

  void selectSlot(int slot) {
    final here = _nearestSlot(_offset);
    final forward = (slot - here) % slotCount;
    final shortest = forward >= slotCount / 2 ? forward - slotCount : forward;
    _settle((here + shortest).toDouble());
  }

  void _settle(double target) {
    _turnLanding = _reduceMotion || target == _offset
        ? null
        : _Landing(_snapSpring, _offset, target);
    if (_turnLanding == null) _offset = target;
  }

  /// Advances both springs by the Flutter ticker's frame delta, in seconds.
  void advance(double seconds) {
    final dt = math.min(.064, math.max(0.0, seconds));
    final turn = _turnLanding;
    if (turn != null) {
      _offset = turn.advance(dt);
      if (turn.finished) _turnLanding = null;
    }
    final look = _tiltLanding;
    if (look != null) {
      _tilt = look.advance(dt);
      if (look.finished) _tiltLanding = null;
    }
  }
}

class _Landing {
  _Landing(this.spring, double from, this.target)
    : simulation = SpringSimulation(spring, from, target, 0),
      initialEnergy = .5 * spring.stiffness * math.pow(from - target, 2);

  final SpringDescription spring;
  final SpringSimulation simulation;
  final double initialEnergy;
  final double target;
  double elapsed = 0;
  bool finished = false;

  double advance(double seconds) {
    elapsed += seconds;
    final x = simulation.x(elapsed);
    final velocity = simulation.dx(elapsed);
    final energy =
        .5 * spring.stiffness * math.pow(x - target, 2) +
        .5 * spring.mass * velocity * velocity;
    finished = energy / initialEnergy <= 6e-9;
    return finished ? target : x;
  }
}
