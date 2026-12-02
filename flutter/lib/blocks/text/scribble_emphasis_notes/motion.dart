import 'dart:math' as math;

/// Every number the annotations use, and the copy (Swift's `ScribbleEmphasisNotesMotion`).
abstract final class ScribbleEmphasisNotesMotion {
  /// Seconds. One autoPlay loop: clean page, six marks draw in order, hold, lift off in reverse, clean page.
  static const loop = 9.0;

  /// The marks, in the order they are drawn.
  static const circle = 0,
      highlight = 1,
      underline = 2,
      bracket = 3,
      note = 4,
      arrow = 5;
  static const markCount = 6;

  /// When each mark draws (ease-in-out cubic from its start to its end), in seconds.
  static const drawStart = [0.9, 1.95, 2.95, 3.9, 4.45, 5.4];
  static const drawEnd = [1.7, 2.75, 3.7, 4.35, 5.4, 5.8];

  /// When each mark lifts off: the stroke retracts from its end back to its start. Last drawn lifts first.
  static const liftStartAt = [7.75, 7.6, 7.45, 7.3, 7.12, 7.0];
  static const liftEndAt = [8.1, 7.9, 7.75, 7.55, 7.47, 7.25];

  /// Everything is on the page between these two.
  static const hold = 6.4;
  static const liftStart = 7.0;

  /// While a finger has the page, unfinished marks finish at this multiple of the loop's speed.
  static const catchUp = 2.5;

  /// autoPlay: 2 s after the last touch the finger's marks lift off and the loop carries on into its own lift-off.
  static const resumeAfter = 2.0;

  /// The ghost finger that drags the highlighter in the loop.
  static const ghostAppear = 1.62,
      ghostShown = 1.82,
      ghostLift = 2.78,
      ghostGone = 3.0,
      ghostSize = 40.0;

  /// A finger's own highlight: seconds to swipe on after a tap, and to lift off.
  static const userDraw = 0.42;
  static const userLift = 0.26;

  /// A touch that travels less than this is a tap (toggle the sentence); further and it marks words.
  static const tapSlop = 8.0;

  /// At most this many finger-made highlights are kept; the oldest goes when one more is made.
  static const userMarks = 8;

  /// Pen. Widths in points; a stroke swells from `taperIn` of its width and thins to `taperOut` at the flick.
  static const penWidth = 2.1;
  static const noteWidth = 1.9;
  static const taperIn = 0.55;
  static const taperOut = 0.32;
  static const taperInSpan = 0.12;
  static const taperOutSpan = 0.22;
  static const jitter = 0.55;
  static const widthNoise = 0.14;
  static const step = 1.6;
  static const penLift = 10.0;

  /// Circle round the term: 1.1 turns from the upper left, spiralling out so the end overlaps the start.
  static const circlePadX = 10.0,
      circleRy = 0.86,
      circleTurns = 1.1,
      circleStart = -2.5,
      circleSpiral = 0.09,
      circleTilt = -0.07;

  /// Wavy underline: amplitude and wavelength in points, below the baseline.
  static const waveDrop = 5.5,
      waveAmp = 2.1,
      waveLength = 13.0,
      waveOvershoot = 3.0,
      waveRise = 1.2;

  /// Highlighter band, as shares of the font size above and below the baseline; multiplied over the text.
  static const bandUp = 0.92,
      bandDown = 0.3,
      bandPadX = 3.0,
      bandWobble = 1.1,
      bandStep = 9.0,
      bandSlant = 3.0,
      bandOpacity = 0.62,
      bandStreak = 0.2;

  /// Margin bracket: a brace, in points from the text's right edge.
  static const braceGap = 7.0,
      braceDepth = 6.0,
      braceNose = 6.0,
      braceCurl = 9.0;

  /// The note: x-height in points and its tilt in radians.
  static const noteXHeight = 12.5, noteTilt = -0.1, noteGap = 0.28;

  /// Arrow head: two strokes of this length at this angle off the shaft.
  static const headLength = 8.5, headSpread = 0.5;

  static double clamp(double v, double lo, double hi) =>
      math.min(math.max(v, lo), hi);
  static double mix(double a, double b, double u) => a + (b - a) * u;

  /// 0 before a, 1 after b.
  static double seg(double t, double a, double b) =>
      clamp((t - a) / (b - a), 0, 1);
  static double easeInOutCubic(double u) =>
      u < 0.5 ? 4 * u * u * u : 1 - math.pow(-2 * u + 2, 3) / 2;

  /// Seeded 0…1.
  static double hash(double n) {
    final s = math.sin(n * 12.9898) * 43758.5453;
    return s - s.floorToDouble();
  }

  /// How much of mark [index] is on the page at loop time t. [cap] freezes the drawing at an earlier time
  /// while the lift-off still runs on t; pass [loop] for no cap.
  static double markAt(double t, double cap, int index) => math.max(
    0,
    easeInOutCubic(seg(math.min(t, cap), drawStart[index], drawEnd[index])) -
        easeInOutCubic(seg(t, liftStartAt[index], liftEndAt[index])),
  );

  /// Where the clock parks when a finger takes the page at t: the pen finishes the mark it is on, and stops.
  static double parkAt(double t) {
    for (var i = 0; i < markCount; i++) {
      if (t > drawStart[i] && t < drawEnd[i]) return drawEnd[i];
    }
    return t;
  }

  /// Opacity of the ghost finger.
  static double ghostAt(double t) =>
      seg(t, ghostAppear, ghostShown) * (1 - seg(t, ghostLift, ghostGone));

  // Copy ("Folio" and the course are invented).
  static const brand = 'Folio';
  static const course = 'Biology · Unit 4';
  static const title = 'Cellular respiration';
  static const meta = 'Lecture 7 · Thu 12 Nov · 4 min read';
  static const label = 'Key idea';
  static const pageNumber = 'p. 142';
  static const tray = 'Highlighter';
  static const hint = 'Tap a sentence, or drag across words';
  static const marked = 'Marked on this page';

  /// Plain ASCII, so character offsets are the same in every stack.
  static const text =
      'Cellular respiration turns glucose into energy the cell can spend. '
      'Most of it is released in the mitochondria, where the electron transport chain pumps protons across the inner membrane. '
      'That gradient drives ATP synthase, making about 30 ATP per glucose. '
      'Without oxygen the chain backs up and the cell falls back on fermentation.';

  static const termCircle = 'mitochondria';
  static const termHighlight = 'electron transport chain';
  static const termUnderline = 'about 30 ATP per glucose';

  /// The sentence the margin bracket holds (0-based).
  static const bracketSentence = 3;

  /// The summary rows under the tray; `mark` is the loop's mark that lights the row.
  static const markedRows = [
    (term: 'mitochondria', how: 'Circled', mark: 0),
    (term: 'electron transport chain', how: 'Highlighted', mark: 1),
    (term: '30 ATP per glucose', how: 'Underlined', mark: 2),
  ];

  /// Highlighter inks (sRGB). Multiplied over the page.
  static const tints = [
    (name: 'Lemon', hex: 0xFFE14A),
    (name: 'Rose', hex: 0xFF9FB6),
    (name: 'Mint', hex: 0x8FE6B4),
  ];
}
