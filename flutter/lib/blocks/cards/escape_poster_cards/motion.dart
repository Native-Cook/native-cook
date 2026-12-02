import 'dart:math' as math;

/// One trip on a poster.
typedef EscapePosterTrip = ({
  String title,
  String date,
  String from,
  String nights,
  String board,
  String photo,
});

/// Four 2.2 s stops make an 8.8 s loop: each holds 1.4 s, then the poster turns through 90 degrees
/// and returns as the next trip over 0.8 s (ease-in-out cubic).
abstract final class EscapePosterCardsMotion {
  static const double loop = 8.8;
  static const double stop = 2.2;
  static const double snap = .45;
  static const double hold = 2;

  static const List<EscapePosterTrip> trips = [
    (
      title: 'Villa\nEscapes',
      date: '03 May 2026',
      from: 'Harbour City',
      nights: '4 nights',
      board: 'Self-catering',
      photo: 'photo-villa',
    ),
    (
      title: 'Winter\nBreaks',
      date: '11 Jan 2026',
      from: 'Harbour City',
      nights: '6 nights',
      board: 'Half board',
      photo: 'photo-snow',
    ),
    (
      title: 'Lake\nWeekends',
      date: '19 Jun 2026',
      from: 'North Gate',
      nights: '2 nights',
      board: 'Breakfast',
      photo: 'photo-forest',
    ),
    (
      title: 'Night Food\nTrails',
      date: '07 Oct 2026',
      from: 'Harbour City',
      nights: '5 nights',
      board: 'Room only',
      photo: 'photo-street',
    ),
  ];

  static double mod(double x, double period) => (x % period + period) % period;
  static int wrap(double x) => mod(x, 4).floor() % 4;
  static double ease(double x) =>
      x < .5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;

  /// The trip index (fractional while turning) at loop time [clock].
  static double index(double clock) {
    final k = (clock / stop).floorToDouble();
    final u = ((clock - k * stop - 1.4) / (stop - 1.4)).clamp(0.0, 1.0);
    return k + ease(u);
  }
}
