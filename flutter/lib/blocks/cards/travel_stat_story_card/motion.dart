import 'dart:math' as math;

/// Numbers of Travel Stat Story Card (Swift `Metrics`).
abstract final class TravelStatStoryCardMotion {
  static const width = 316.0, height = 424.0, radius = 32.0;
  static const edge = 13.0, pad = 26.0, chip = 34.0;
  static const figureTop = 104.0, figureHeight = 88.0, textTop = 219.0;
  static const thumbTop = 298.0, thumbWidth = 108.0, thumbHeight = 54.0;
  static const barTop = 392.0, barWidth = 236.0, barHeight = 3.0, barGap = 8.0;

  /// autoPlay: a story stays [story] seconds; the first change comes [firstAt] s after the card appears.
  static const story = 2.8, firstAt = .9;

  /// After a tap the loop waits this long before it moves on from the tapped story.
  static const resumeAfter = 2.0;

  // A story change, in seconds after it begins.
  static const leave = .26, enterAt = .32, enterStagger = .06, enter = .46;
  static const rise = 12.0;
  static const coverAt = .06, coverIn = .26, coverOutAt = .42, coverOut = .5;
  static const coverZoom = .12, blur = 12.0, blurOutAt = .38, blurOut = .4;
  static const glow = .6, count = .9, countFrom = .15, segmentFade = .3;
  static const calmFade = .2;

  /// Three stories of [story] seconds.
  static double loopFor(int stories) => story * stories;
}

typedef _M = TravelStatStoryCardMotion;

/// Where every part of the card stands [elapsed] seconds after a story came in (Swift `Motion`).
/// Reused: [set] it once per frame.
class TssMotion {
  double elapsed = 10;

  /// Reduced motion: stories cross-fade and nothing else moves.
  bool calm = false;

  void set(double elapsed, {required bool calm}) {
    this.elapsed = elapsed;
    this.calm = calm;
  }

  double _ramp(double start, double length) =>
      ((elapsed - start) / length).clamp(0.0, 1.0);
  static double _easeOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
  static double _easeInOut(double t) => t * t * (3 - 2 * t);

  /// Opacity of the story that is going away.
  double get leaving =>
      1 - (calm ? _ramp(0, _M.calmFade) : _easeOut(_ramp(0, _M.leave)));

  /// Opacity of one part of the incoming story (0 header, 1 figure, 2 text, 3 thumbnails).
  double entering(int part) {
    if (calm) return _ramp(0, _M.calmFade);
    return _easeOut(_ramp(_M.enterAt + _M.enterStagger * part, _M.enter));
  }

  /// How far below its place a part of the incoming story still is.
  double lift(int part) => calm ? 0 : _M.rise * (1 - entering(part));

  double get cover {
    if (calm) return 0;
    return _easeInOut(_ramp(_M.coverAt, _M.coverIn)) *
        (1 - _easeInOut(_ramp(_M.coverOutAt, _M.coverOut)));
  }

  double get coverScale =>
      1 +
      _M.coverZoom *
          (1 -
              _easeOut(
                _ramp(_M.coverAt, _M.coverOutAt + _M.coverOut - _M.coverAt),
              ));

  double get blur {
    if (calm) return 0;
    return _M.blur *
        _easeInOut(_ramp(0, _M.leave)) *
        (1 - _easeInOut(_ramp(_M.blurOutAt, _M.blurOut)));
  }

  /// Opacity of story [i]'s glow. Glows are stacked in order, so the one on top does the fading.
  double glow(int i, int index, int previous) {
    final mixed = _easeInOut(_ramp(0, calm ? _M.calmFade : _M.glow));
    if (i == index) return i > previous ? mixed : 1;
    if (i == previous) return i > index ? 1 - mixed : (mixed < 1 ? 1 : 0);
    return 0;
  }

  int count(int figure) {
    if (calm) return figure;
    final from = (figure * _M.countFrom).roundToDouble();
    return (from + (figure - from) * _easeOut(_ramp(_M.enterAt, _M.count)))
        .round();
  }

  /// Share of the current story's segment that is lit.
  double get fill => calm ? 1 : _ramp(0, _M.story);

  /// Opacity of the previous story's segment.
  double get fading => 1 - _ramp(0, _M.segmentFade);
}
